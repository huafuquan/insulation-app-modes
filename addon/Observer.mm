// Capability-gated SpringBoard observer. No scene mutation or host creation.
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <notify.h>
#import <dlfcn.h>
#import "CustomCPUPreferences.h"
#import "SharedState.h"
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
    if (!scene || [scene instancesRespondToSelector:NSSelectorFromString(@"accessibilitySceneIsForegroundVisible")]) return;
    inAXHandle = dlopen("/System/Library/PrivateFrameworks/AXFrontBoardUtils.framework/AXFrontBoardUtils", RTLD_LAZY | RTLD_LOCAL);
    if (!inAXHandle) NSLog(@"[InsulationObserver] AXFrontBoardUtils unavailable; visibility gating will follow global");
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
    inPrefs = INCustomCPURead();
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
    INDiagValue("observer","publishCode",code);
    if (inStateToken == NOTIFY_TOKEN_INVALID) return;
    if (notify_set_state(inStateToken,INRuntimePack((uint32_t)time(NULL),code)) == NOTIFY_STATUS_OK)
        notify_post(IN_RUNTIME_NOTIFY);
}
static void INEvaluate(void) {
    NSCAssert(NSThread.isMainThread,@"main-thread observer");
    INDiagValue("observer","heartbeat",time(NULL));
    unsigned code = 0;
    @try {
        INReload(); // Includes original global prefs, whose notification is not assumed.
        if (![inPrefs[INCustomCPUEnabledKey] respondsToSelector:@selector(boolValue)] ||
            ![inPrefs[INCustomCPUEnabledKey] boolValue]) { INPublish(0); return; }
        BOOL known = NO;
        id lock = INGet(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
        BOOL locked = INFlag(lock,@"isUILocked",&known);
        if (!known || locked) { INPublish(0); return; }
        id manager = INGet(NSClassFromString(@"FBSceneManager"),@"sharedInstance");
        SEL selector = NSSelectorFromString(@"enumerateScenesWithBlock:");
        NSMethodSignature *sig = [manager methodSignatureForSelector:selector];
        const char *r = sig ? INType(sig.methodReturnType) : NULL;
        const char *a = sig && sig.numberOfArguments == 3 ? INType([sig getArgumentTypeAtIndex:2]) : NULL;
        if (![manager respondsToSelector:selector] || !r || *r!='v' || !a || strcmp(a,"@?")) {
            INPublish(0); return;
        }
        __block BOOL incomplete = NO, custom = NO;
        __block NSUInteger count = 0;
        __block NSString *winner = nil;
        NSMutableSet *seen = [NSMutableSet set];
        // Existing Split source uses (id, BOOL *). Runtime @? does not encode block args.
        // Never read/write stop: safe even on a one-argument system implementation.
        void (^visit)(id,BOOL *) = ^(id scene,__unused BOOL *stop) {
            if (++count > 128) { incomplete=YES; return; }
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
            if (!k) { incomplete=YES; return; }
            if (!valid) return;
            BOOL system=INFlag(scene,@"accessibilitySceneBelongsToTheSystemApp",&k);
            if (!k) { incomplete=YES; return; }
            if (system) return;
            BOOL app=INFlag(scene,@"accessibilitySceneOwnerIsAUIApplication",&k);
            if (!k) { incomplete=YES; return; }
            if (!app) return;
            BOOL main=INFlag(scene,@"accessibilityIsSceneOnMainScreen",&k);
            if (!k) { incomplete=YES; return; }
            if (!main) return;
            BOOL visible=INFlag(scene,@"accessibilitySceneIsForegroundVisible",&k);
            if (!k) { incomplete=YES; return; }
            if (!visible) return;
            BOOL occluded=INFlag(scene,@"accessibilityIsSceneOccluded",&k);
            if (!k) { incomplete=YES; return; }
            if (occluded) return;
            NSString *bundle=INBundle(scene);
            if (!bundle) { incomplete=YES; return; }
            if ([bundle isEqual:@"com.apple.springboard"] || [seen containsObject:bundle]) return;
            [seen addObject:bundle];
            NSString *override=INCustomCPUEffectiveOverride(inPrefs,bundle);
            if (override) custom=YES;
            NSString *effective=override ?: inGlobal;
            if (!effective) { incomplete=YES; return; }
            if (INRank(effective)>INRank(winner)) winner=effective;
        };
        ((void(*)(id,SEL,id))objc_msgSend)(manager,selector,visit);
        // A partial collection must never silently select a lower mode.
        if (!incomplete && custom && seen.count) code=INCode(winner);
    } @catch (__unused NSException *e) { code=0; }
    INPublish(code);
}
static void INQueueEvaluation(void) {
    if (inQueued) return;
    inQueued=YES;
    dispatch_async(dispatch_get_main_queue(),^{inQueued=NO; INEvaluate();});
}
__attribute__((constructor)) static void INObserverStart(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"]) return;
    dispatch_async(dispatch_get_main_queue(),^{
        if (notify_register_check(IN_RUNTIME_NOTIFY,&inStateToken)!=NOTIFY_STATUS_OK) return;
        INLoadVisibilityCategory();
        int token;
        notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){INQueueEvaluation();});
        // Known state-change hints, not a substitute for the bounded fallback poll.
        notify_register_dispatch("com.apple.springboard.lockstate",&token,dispatch_get_main_queue(),^(__unused int t){INQueueEvaluation();});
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
