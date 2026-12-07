// Capability-gated SpringBoard observer. No scene mutation or host creation.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <notify.h>
#import <dlfcn.h>
#import "CustomCPUPreferences.h"
#import "SharedState.h"
#import "Diagnostic.h"
#import "DiagnosticState.h"
#include <string.h>

static int inStateToken = NOTIFY_TOKEN_INVALID;
static dispatch_source_t inTimer;
static NSDictionary *inPrefs;
static NSString *inGlobal;
static BOOL inQueued;
static void *inAXHandle;
static void INLoadVisibilityCategory(void) {
    // Image path is in FBScene-ios16.h and iPhoneOS16.5 SDK's AXFrontBoardUtils.tbd.
    // Keep loaded: unloading ObjC categories is unsafe. No arbitrary paths or AX activation.
    Class scene = NSClassFromString(@"FBScene");
    if (!scene) { INDiagnosticEmit(@"AX load blocked=FBScene-absent"); return; }
    NSArray *required=@[@"accessibilitySceneIsForegroundVisible", @"accessibilitySceneBelongsToTheSystemApp",
        @"accessibilitySceneOwnerIsAUIApplication", @"accessibilityIsSceneOnMainScreen", @"accessibilityIsSceneOccluded"];
    BOOL complete=YES;
    for (NSString *key in required) if (![scene instancesRespondToSelector:NSSelectorFromString(key)]) complete=NO;
    if (complete) { INDiagnosticEmit(@"AX required selectors already present"); return; }
    inAXHandle = dlopen("/System/Library/PrivateFrameworks/AXFrontBoardUtils.framework/AXFrontBoardUtils", RTLD_LAZY | RTLD_LOCAL);
    NSMutableArray *missing=[NSMutableArray array];
    for (NSString *key in required) if (![scene instancesRespondToSelector:NSSelectorFromString(key)]) [missing addObject:key];
    INDiagnosticEmit([NSString stringWithFormat:@"AX load=%d missing=%@",inAXHandle!=NULL,missing]);
}

static const char *INType(const char *p) {
    while (p && *p && strchr("rnNoORV", *p)) ++p;
    return p;
}
static BOOL INCan(id o, NSString *key, char result) {
    if (!o || ![o respondsToSelector:NSSelectorFromString(key)]) return NO;
    NSMethodSignature *s = [o methodSignatureForSelector:NSSelectorFromString(key)];
    const char *r = s ? INType(s.methodReturnType) : NULL;
    return s && s.numberOfArguments == 2 && r &&
        (result == 'B' ? (*r == 'B' || *r == 'c') : *r == result);
}
static id INGet(id o, NSString *key) {
    return INCan(o,key,'@') ? ((id(*)(id,SEL))objc_msgSend)(o,NSSelectorFromString(key)) : nil;
}
static BOOL INFlag(id o, NSString *key, BOOL *known) {
    *known = INCan(o,key,'B');
    return *known ? ((BOOL(*)(id,SEL))objc_msgSend)(o,NSSelectorFromString(key)) : NO;
}
static void INReload(void) {
    INDiagnosticPrefs(@"observer");
    inPrefs = INCustomCPURead();
    INDiagValue("observer","configReadable",[[NSFileManager defaultManager] isReadableFileAtPath:INCustomCPUPlistPath()]);
    INDiagValue("observer","enabled",[inPrefs[INCustomCPUEnabledKey] boolValue]);
    INDiagnosticState(2,[NSString stringWithFormat:@"observer enabled=%d",[inPrefs[INCustomCPUEnabledKey] respondsToSelector:@selector(boolValue)] && [inPrefs[INCustomCPUEnabledKey] boolValue]]);
    // Global file remains separate. Preserve the header's jbroot/path mapping.
    NSString *path = [[INCustomCPUPlistPath() stringByDeletingLastPathComponent]
        stringByAppendingPathComponent:@"com.doimty.insulation-prefs.plist"];
    id mode = [NSDictionary dictionaryWithContentsOfFile:path][@"thermalPowerMode"];
    inGlobal = INCustomCPUValidMode(mode) ? mode : @"off";
}
static int INRank(NSString *mode) {
    return [mode isEqual:@"fullPower"] ? 3 : [mode isEqual:@"off"] ? 2 :
        [mode isEqual:@"lowPower"] ? 1 : 0;
}
static unsigned INCode(NSString *mode) {
    return [mode isEqual:@"off"] ? 1 : [mode isEqual:@"lowPower"] ? 2 :
        [mode isEqual:@"fullPower"] ? 3 : 0;
}
// No parsing of scene IDs. Getter is declared in the locally supplied
// roothide-theos/vendor/include/FrontBoard/FBProcess.h; target ABI still guarded.
static NSString *INBundle(id scene) {
    id process = INGet(scene,@"clientProcess");
    id bundle = INGet(process,@"bundleIdentifier");
    if (![bundle isKindOfClass:NSString.class] || ![bundle length]) return nil;
    return bundle;
}
static void INPublish(unsigned code) {
    INDiagValue("observer","heartbeat",time(NULL));
    INDiagValue("observer","publishTime",time(NULL));
    INDiagValue("observer","publishCode",code);
    if (inStateToken == NOTIFY_TOKEN_INVALID) { INDiagnosticState(4,@"publish invalid-token"); return; }
    int status=notify_set_state(inStateToken,INRuntimePack((uint32_t)time(NULL),code));
    int post=status==NOTIFY_STATUS_OK ? (int)notify_post(IN_RUNTIME_NOTIFY) : -1;
    INDiagnosticState(4,[NSString stringWithFormat:@"publish code=%u set=%d post=%d",code,status,post]);
    INDiagValue("observer","publishSet",status);
    INDiagValue("observer","publishPost",post);
}
static void INEvaluate(void) {
    NSCAssert(NSThread.isMainThread,@"main-thread observer");
    unsigned code = 0;
    __block NSString *reason=@"no-custom-visible-app";
    __block NSUInteger count=0;
    __block NSUInteger qualified=0;
    __block NSString *firstClass=@"none";
    __block BOOL incomplete=NO, custom=NO;
    @try {
        INReload(); // Includes original global prefs, whose notification is not assumed.
        if (![inPrefs[INCustomCPUEnabledKey] respondsToSelector:@selector(boolValue)] ||
            ![inPrefs[INCustomCPUEnabledKey] boolValue]) { INDiagnosticState(3,@"observer reason=disabled count=0 qualified=0 custom=0 incomplete=0"); INPublish(0); return; }
        BOOL known = NO;
        id lock = INGet(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
        BOOL locked = INFlag(lock,@"isUILocked",&known);
        if (!known || locked) { INDiagnosticState(3,known ? @"observer reason=locked count=0 qualified=0 custom=0 incomplete=0" : @"observer reason=lock-capability-unknown count=0 qualified=0 custom=0 incomplete=0"); INPublish(0); return; }
        id manager = INGet(NSClassFromString(@"FBSceneManager"),@"sharedInstance");
        SEL selector = NSSelectorFromString(@"enumerateScenesWithBlock:");
        NSMethodSignature *sig = [manager methodSignatureForSelector:selector];
        const char *r = sig ? INType(sig.methodReturnType) : NULL;
        const char *a = sig && sig.numberOfArguments == 3 ? INType([sig getArgumentTypeAtIndex:2]) : NULL;
        if (![manager respondsToSelector:selector] || !r || *r!='v' || !a || strcmp(a,"@?")) {
            INDiagnosticState(3,@"observer reason=enumerator-absent-or-ABI-mismatch count=0 qualified=0 custom=0 incomplete=0"); INPublish(0); return;
        }
        __block NSString *winner = nil;
        NSMutableSet *seen = [NSMutableSet set];
        // Existing Split source uses (id, BOOL *). Runtime @? does not encode block args.
        // Never read/write stop: safe even on a one-argument system implementation.
        void (^visit)(id,BOOL *) = ^(id scene,__unused BOOL *stop) {
            if (++count > 128) { if (!incomplete) { reason=@"too-many-scenes"; firstClass=NSStringFromClass([scene class]); } incomplete=YES; return; }
            void (^unknown)(NSString *)=^(NSString *key) {
                if (!incomplete) { reason=key; firstClass=NSStringFromClass([scene class]) ?: @"unknown"; }
                incomplete=YES;
            };
            id specification=INGet(scene,@"specification");
            Class appSpec=NSClassFromString(@"UIApplicationSceneSpecification");
            // Both FBScene.specification and UIApplicationSceneSpecification have supplied headers.
            if (specification && appSpec && ![specification isKindOfClass:appSpec]) return;
            BOOL k=NO;
            // Explicit owner=false filters system/non-UIApplication scenes before completeness checks.
            BOOL owner=INFlag(scene,@"accessibilitySceneOwnerIsAUIApplication",&k);
            if (k && !owner) return;
            NSString *earlyBundle=INBundle(scene);
            if ([earlyBundle isEqual:@"com.apple.springboard"]) return;
            BOOL valid=INFlag(scene,@"isValid",&k);
            if (!k) { unknown(@"scene-valid-capability-unknown"); return; }
            if (!valid) return;
            BOOL system=INFlag(scene,@"accessibilitySceneBelongsToTheSystemApp",&k);
            if (!k) { unknown(@"scene-system-capability-unknown"); return; }
            if (system) return;
            BOOL app=INFlag(scene,@"accessibilitySceneOwnerIsAUIApplication",&k);
            if (!k) { unknown(@"scene-owner-capability-unknown"); return; }
            if (!app) return;
            BOOL main=INFlag(scene,@"accessibilityIsSceneOnMainScreen",&k);
            if (!k) { unknown(@"scene-screen-capability-unknown"); return; }
            if (!main) return;
            BOOL visible=INFlag(scene,@"accessibilitySceneIsForegroundVisible",&k);
            if (!k) { unknown(@"scene-visible-capability-unknown"); return; }
            if (!visible) return;
            BOOL occluded=INFlag(scene,@"accessibilityIsSceneOccluded",&k);
            if (!k) { unknown(@"scene-occluded-capability-unknown"); return; }
            if (occluded) return;
            NSString *bundle=INBundle(scene);
            if (!bundle) { unknown(@"bundle-unknown"); return; }
            if ([bundle isEqual:@"com.apple.springboard"] || [seen containsObject:bundle]) return;
            [seen addObject:bundle];
            NSString *override=INCustomCPUEffectiveOverride(inPrefs,bundle);
            if (override) custom=YES;
            NSString *effective=override ?: inGlobal;
            if (!effective) { unknown(@"effective-mode-unknown"); return; }
            if (INRank(effective)>INRank(winner)) winner=effective;
        };
        ((void(*)(id,SEL,id))objc_msgSend)(manager,selector,visit);
        // A partial collection must never silently select a lower mode.
        qualified=seen.count;
        if (!incomplete && custom && seen.count) { code=INCode(winner); reason=@"published"; }
    } @catch (NSException *e) { code=0; reason=[@"exception:" stringByAppendingString:e.name ?: @"unknown"]; }
    INDiagnosticState(3,[NSString stringWithFormat:@"observer reason=%@ firstClass=%@ count=%lu qualified=%lu custom=%d incomplete=%d global=%@ code=%u",reason,firstClass,(unsigned long)count,(unsigned long)qualified,custom,incomplete,inGlobal,code]);
    INPublish(code);
}
static void INQueueEvaluation(void) {
    if (inQueued) return;
    inQueued=YES;
    dispatch_async(dispatch_get_main_queue(),^{inQueued=NO; INEvaluate();});
}
__attribute__((constructor)) static void INObserverStart(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"]) return;
    time_t constructorTime=time(NULL);
    dispatch_async(dispatch_get_main_queue(),^{
        INDiagnosticStart();
        INDiagValue("observer","constructor",constructorTime);
        INDiagValue("observer","initialized",time(NULL));
        INDiagnosticEmit(@"observer main-queue initialization reached");
        int status=notify_register_check(IN_RUNTIME_NOTIFY,&inStateToken);
        INDiagnosticEmit([NSString stringWithFormat:@"notify register publisher=%d",status]);
        if (status!=NOTIFY_STATUS_OK) return;
        INLoadVisibilityCategory();
        int token;
        int configStatus=notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){INQueueEvaluation();});
        // Known state-change hints, not a substitute for the bounded fallback poll.
        int lockStatus=notify_register_dispatch("com.apple.springboard.lockstate",&token,dispatch_get_main_queue(),^(__unused int t){INQueueEvaluation();});
        INDiagnosticEmit([NSString stringWithFormat:@"notify register config=%d lock=%d",configStatus,lockStatus]);
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){INQueueEvaluation();}];
        inTimer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
        // One bounded scene pass every two seconds; no window-tree enumeration.
        // No verified scene lifecycle callback is available in the supplied headers.
        dispatch_source_set_timer(inTimer,dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),2*NSEC_PER_SEC,100*NSEC_PER_MSEC);
        dispatch_source_set_event_handler(inTimer,^{INEvaluate();});
        dispatch_resume(inTimer);
        INEvaluate();
    });
}
