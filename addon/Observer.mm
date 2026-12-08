// Capability-gated SpringBoard observer. No scene mutation or host creation.
#import <UIKit/UIKit.h>
#import <CallKit/CallKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <notify.h>
#import <dlfcn.h>
#import "CustomCPUPreferences.h"
static void INQueueEvaluation(void);
#import "GlobalPolicy.h"
#import "BatteryManual.h"
#include <string.h>

// Public SDK CXCallObserver/CXCall only. Ringing/dialing does not count;
// connected, non-ended calls (including held calls) count. Unknown fails closed.
static void INQueueEvaluation(void);
static void INQueueLPMEvaluation(void);
@interface INCallState : NSObject <CXCallObserverDelegate> {
    int _refreshPending;
}
@property(strong) CXCallObserver *observer;
@property BOOL connected;
@property BOOL known;
@property(strong) dispatch_queue_t queue;
- (void)refresh;
@end
@implementation INCallState
- (instancetype)init {
    if ((self = [super init])) {
        _queue = dispatch_queue_create("insulation.call-state", DISPATCH_QUEUE_SERIAL);
        _observer = [CXCallObserver new];
        [_observer setDelegate:self queue:_queue];
        [self refresh];
    }
    return self;
}
- (void)refresh {
    // calls may block during initial retrieval; never block SpringBoard main.
    if (__atomic_exchange_n(&_refreshPending, 1, __ATOMIC_ACQ_REL)) return;
    __weak INCallState *weakSelf = self;
    dispatch_async(self.queue, ^{
        INCallState *s = weakSelf; if (!s) return;
        BOOL known = NO, connected = NO;
        @try {
            NSArray<CXCall *> *calls = s.observer.calls;
            known = [calls isKindOfClass:NSArray.class];
            for (CXCall *call in calls) {
                if (![call isKindOfClass:CXCall.class]) { known = NO; break; }
                if (call.hasConnected && !call.hasEnded) connected = YES;
            }
        } @catch (__unused NSException *e) { known = NO; }
        dispatch_async(dispatch_get_main_queue(), ^{
            INCallState *owner = weakSelf; if (!owner) return;
            BOOL value = known && connected;
            BOOL changed = owner.known != known || owner.connected != value;
            owner.known = known; owner.connected = value;
            __atomic_store_n(&owner->_refreshPending, 0, __ATOMIC_RELEASE);
            if (changed) INQueueEvaluation();
        });
    });
}
- (void)callObserver:(CXCallObserver *)observer callChanged:(CXCall *)call {
    (void)observer; (void)call; [self refresh];
}
- (void)dealloc { [_observer setDelegate:nil queue:NULL]; }
@end
static INCallState *inCallState;

static dispatch_source_t inTimer;
static NSDictionary *inPrefs;
static NSString *inGlobal;
static BOOL inQueued, inWasEnabled, inDidEvaluate;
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
#import "ManualCC.h"
#import "LPMPolicy.h"
static BOOL inLPMQueued;
static void INQueueLPMEvaluation(void) {
    if (inLPMQueued) return;
    inLPMQueued=YES;
    // Thermal latest-only commit is 350ms. Never call a synchronous system setter
    // before consuming a new manual revision / committing its thermal decision.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,500*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        inLPMQueued=NO;
        if (inCommitQueued) {INQueueLPMEvaluation();return;}
        INLPMEvaluate();
    });
}
static void INReload(void) {
    inPrefs = INCustomCPURead();
    BOOL ready=INPrepareDefault(inPrefs);
    
    inGlobal=ready ? inDefault : nil;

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
static NSString *inEvaluationRevision;
// Ownership is acquired by an actual rule match, never by the master switch.
// A nil decision releases an earlier rule once; otherwise it is read-only.
static BOOL inRuleOwned, inRestoring;
static NSString *inRestoreRevision, *inOwnerRevision;
static void INPublish(unsigned code) {
    BOOL matched=code!=0;
    BOOL releasing=inRuleOwned && !matched && [inOwnerRevision isEqual:INCurrentRevision()];
    if (matched) inOwnerRevision=inEvaluationRevision;
    if (releasing) {inRestoring=YES;inRestoreRevision=inEvaluationRevision;}
    if (inRestoring && ![inRestoreRevision isEqual:INCurrentRevision()]) inRestoring=NO;
    if (inRestoring && !inCommitQueued && [INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:inGlobal]) inRestoring=NO;
    inRuleOwned=matched;
    if (matched) inRestoring=NO;
    if (!matched && !inRestoring) { inPending=nil; inDecisionRevision=nil; return; }
    if (![inEvaluationRevision isEqual:INCurrentRevision()]) {inPending=nil;INQueueEvaluation();return;}
    NSString *target=code==1 ? @"off" : code==2 ? @"lowPower" : code==3 ? @"fullPower" : inGlobal;
    
    INSubmit(target);
}
static void INEvaluate(void) {
    NSCAssert(NSThread.isMainThread,@"main-thread observer");
    
    INQueueLPMEvaluation();
    unsigned code = 0;
    @try {
        INInstallManualCC();
        INManualResume();
        inEvaluationRevision=INCurrentRevision();
        INReload();
        INBatteryUpdate(inPrefs, UIDevice.currentDevice.batteryLevel);
        BOOL enabled=[inPrefs[INCustomCPUEnabledKey] respondsToSelector:@selector(boolValue)] && [inPrefs[INCustomCPUEnabledKey] boolValue];
        BOOL release=inDidEvaluate && inWasEnabled && !enabled;
        inDidEvaluate=YES; inWasEnabled=enabled;
        if (!enabled) {
            // Cancel an older queued automatic decision. Restore only on the edge;
            // a cold disabled observer never takes ownership of the global mode.
            inPending=nil;
            if (release && inGlobal) INPublish(0);
            return;
        }
        if (!inGlobal) return;
        UIDeviceBatteryState batteryState = UIDevice.currentDevice.batteryState;
        if (INChargingRestoresDefault(inPrefs, batteryState)) {
            INPublish(0); return; // policy-only default; master configuration remains untouched
        }
        BOOL known = NO;
        id lock = INGet(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
        BOOL locked = INFlag(lock,@"isUILocked",&known);
        NSString *rule = INRuleOverride(inPrefs, known && locked, inCallState.known && inCallState.connected, UIDevice.currentDevice.batteryLevel, inBatteryCycle.low, inBatteryCycle.high);
        // App rules outrank other rules only with verified unlocked visibility.
        if (!known || locked) { INPublish(INCode(rule)); return; }
        id manager = INGet(NSClassFromString(@"FBSceneManager"),@"sharedInstance");
        SEL selector = NSSelectorFromString(@"enumerateScenesWithBlock:");
        NSMethodSignature *sig = [manager methodSignatureForSelector:selector];
        const char *r = sig ? INType(sig.methodReturnType) : NULL;
        const char *a = sig && sig.numberOfArguments == 3 ? INType([sig getArgumentTypeAtIndex:2]) : NULL;
        if (![manager respondsToSelector:selector] || !r || *r!='v' || !a || strcmp(a,"@?")) {
            INPublish(INCode(rule)); return;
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
        else code=INCode(rule);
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
    INManualResumeStart();
    INBatteryStart();
    dispatch_async(dispatch_get_main_queue(),^{
        INLoadVisibilityCategory();
        inCallState = [INCallState new];
        UIDevice.currentDevice.batteryMonitoringEnabled = YES;
        for (NSNotificationName name in @[UIDeviceBatteryLevelDidChangeNotification, UIDeviceBatteryStateDidChangeNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil
                queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){INQueueEvaluation();}];
        }
        int token;
        notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){INQueueEvaluation();});
        notify_register_dispatch(INManualNotify,&token,dispatch_get_main_queue(),^(__unused int t){INQueueEvaluation();});
        // Known state-change hints, not a substitute for the bounded fallback poll.
        notify_register_dispatch("com.apple.springboard.lockstate",&token,dispatch_get_main_queue(),^(__unused int t){INQueueEvaluation();});
        [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){INInstallManualCC();}];
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){INQueueEvaluation();}];
        inTimer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,dispatch_get_main_queue());
        // One bounded scene pass every two seconds; no window-tree enumeration.
        // No verified scene lifecycle callback is available in the supplied headers.
        dispatch_source_set_timer(inTimer,dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),2*NSEC_PER_SEC,100*NSEC_PER_MSEC);
        dispatch_source_set_event_handler(inTimer,^{[inCallState refresh]; INEvaluate();});
        dispatch_resume(inTimer);
        INEvaluate();
    });
}
