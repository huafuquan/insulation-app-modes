#pragma once
// Backend evidence: ScreenCore 1.1.6 SCLowPowerModeToolToggle 0x12178,
// _PMLowPowerMode/sharedInstance/getPowerMode/setPowerMode:fromSource:.
// No inferred setter is called unless its complete runtime signature matches.
static unsigned inLPMFailures;
static NSTimeInterval inLPMNext;
// Only a combined automation falling edge owns an OFF request. Once OFF is
// observed, inactive polling releases ownership so a later manual ON survives.
static BOOL inLPMAutomationWasActive, inLPMReleasePending;
// Runtime per charging-hit cycle ownership; no persisted charging preference changes.
static NSString *inLPMManualRevision;
static BOOL inLPMChargingHit, inLPMChargingOverride;
static int inLPMChargingManual;
static NSDictionary *inLPMChargingConfig;
static void INLPMChargingStep(NSDictionary *p,BOOL external) {
 BOOL hit=[p[INChargingDefaultKey] boolValue] && external;
 NSDictionary *intent=[p[@"lpmManualV1"] isKindOfClass:NSDictionary.class]?p[@"lpmManualV1"]:nil;
 NSString *revision=[intent[@"revision"] isKindOfClass:NSString.class]?intent[@"revision"]:nil;
 BOOL changed=revision && ![revision isEqual:inLPMManualRevision];
 NSDictionary *config=@{@"charge":p[INChargingDefaultKey] ?: @NO,@"lock":p[@"lpmLock"] ?: @NO,@"low":p[@"lpmLowMode"] ?: @NO};
 if(!hit || !inLPMChargingHit || ![config isEqual:inLPMChargingConfig])inLPMChargingOverride=NO;
 inLPMChargingConfig=config;
 // A new explicit interaction made while charging may override this cycle.
 // Baseline old revisions are consumed outside hit; never resurrect on replug.
 if(hit && changed && [intent[@"charging"] boolValue]){inLPMChargingOverride=YES;inLPMChargingManual=[intent[@"on"] boolValue];}
 inLPMManualRevision=revision;inLPMChargingHit=hit;
}
static int INLPMResolve(NSDictionary *p,BOOL external,BOOL locked,BOOL low,BOOL actual) {
 INLPMChargingStep(p,external);
 BOOL hit=([p[@"lpmLock"] boolValue]&&locked)||([p[@"lpmLowMode"] boolValue]&&low);
 if(inLPMAutomationWasActive&&!hit)inLPMReleasePending=YES;
 inLPMAutomationWasActive=hit;
 if([p[INChargingDefaultKey] boolValue]&&external){inLPMReleasePending=NO;return inLPMChargingOverride?inLPMChargingManual:0;}
 if([p[@"lpmAlways"] boolValue]||hit){inLPMReleasePending=NO;return 1;}
 if(inLPMReleasePending){if(actual)return 0;inLPMReleasePending=NO;}
 return -1;
}
static BOOL INLPMSetterMatches(id manager, SEL sel) {
 NSMethodSignature *s=[manager methodSignatureForSelector:sel];
 if (![manager respondsToSelector:sel] || !s || s.numberOfArguments!=4) return NO;
 const char *r=INType(s.methodReturnType), *a=INType([s getArgumentTypeAtIndex:2]), *b=INType([s getArgumentTypeAtIndex:3]);
 // ARM64 NSInteger is q, object is @. Boolean status only; unknown fails closed.
 return r && (!strcmp(r,"B") || !strcmp(r,"c")) && a && !strcmp(a,"q") && b && !strcmp(b,"@");
}
static void INLPMEvaluateSnapshot(NSDictionary *p) {
 NSCAssert(NSThread.isMainThread,@"LPM main-thread owner");

 BOOL known=NO;
 id lock=INGet(NSClassFromString(@"SBLockScreenManager"),@"sharedInstance");
 BOOL locked=INFlag(lock,@"isUILocked",&known);
 UIDeviceBatteryState state=UIDevice.currentDevice.batteryState;
 BOOL external=state==UIDeviceBatteryStateCharging || state==UIDeviceBatteryStateFull;
 NSDictionary *native=INReadDictionary(INGlobalPath());
 // Thermal suspension is not system LPM ownership. In particular Charging/Full
 // must still force OFF, and no automation means leave manual system LPM alone.
 // This policy never writes/clears thermalOverridesSuspended.
 // Use only actual on-disk committed mode, not planned/pending/default intent.
 int desired=INLPMResolve(p,external,known && locked,[native[@"thermalPowerMode"] isEqual:@"lowPower"],NSProcessInfo.processInfo.lowPowerModeEnabled);
 if(desired<0) {inLPMFailures=0;inLPMNext=0;return;}
 if(NSProcessInfo.processInfo.lowPowerModeEnabled==(BOOL)desired) {inLPMFailures=0;inLPMNext=0;return;}
 NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
 if(now<inLPMNext)return;
 // Framework retained for process lifetime. Missing class / entitlement -> bounded retry.
 static void *handle;
 if(!handle)handle=dlopen("/System/Library/PrivateFrameworks/LowPowerMode.framework/LowPowerMode",RTLD_LAZY|RTLD_LOCAL);
 id manager=INGet(NSClassFromString(@"_PMLowPowerMode"),@"sharedInstance");
 SEL setter=NSSelectorFromString(@"setPowerMode:fromSource:");
 @try {
  if(INLPMSetterMatches(manager,setter)) ((BOOL(*)(id,SEL,NSInteger,id))objc_msgSend)(manager,setter,(NSInteger)desired,@"SpringBoard");
 } @catch(__unused NSException *e) {}
 // Do not trust the setter return value as an ACK. Re-read public system state.
 if(NSProcessInfo.processInfo.lowPowerModeEnabled==(BOOL)desired) {if(desired==0)inLPMReleasePending=NO;inLPMFailures=0;inLPMNext=0;}
 else {inLPMFailures=MIN(inLPMFailures+1,6u);inLPMNext=now+MIN(60.0,(double)(1u<<inLPMFailures));}
}
