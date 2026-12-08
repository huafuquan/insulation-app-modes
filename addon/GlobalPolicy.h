#pragma once
#import "CustomCPUPreferences.h"
#import "ManualIntent.h"
#import <CoreFoundation/CoreFoundation.h>
// Observer owns this coordinator on SpringBoard main queue. UI never writes state.
static NSString *INGlobalPath(void) {
 return [[INCustomCPUPlistPath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"com.doimty.insulation-prefs.plist"];
}
static NSString *INStatePath(void) {
 return [[INCustomCPUPlistPath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"com.doimty.insulation-appmode6-state.plist"];
}
static NSDictionary *INReadDictionary(NSString *path) {
 id d=[NSDictionary dictionaryWithContentsOfFile:path];return [d isKindOfClass:NSDictionary.class]?d:nil;
}
static NSString *inDefault, *inPending, *inLastCommitted;
static BOOL inCommitQueued, inCaptured;
static NSTimeInterval inLastAttempt;
static unsigned inFailures;
static NSString *inDecisionRevision;
static NSString *INCurrentRevision(void) {
 id r=INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent])[@"revision"];
 return [r isKindOfClass:NSString.class] ? r : @"";
}
// Dedicated state survives SpringBoard exit/restart. Never recapture a temporary global.
static BOOL INPrepareDefault(NSDictionary *prefs) {
 NSDictionary *state=INReadDictionary(INStatePath());
 if (!state && [[NSFileManager defaultManager] fileExistsAtPath:INStatePath()]) return NO;
 NSString *saved=state[@"defaultMode"];

 
 if (!INCustomCPUValidMode(saved)) {
  NSDictionary *intent=INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent]);
  saved=intent[@"mode"] ?: prefs[@"homeCPUMode"];
 }
 if (!INCustomCPUValidMode(saved)) {
  saved=INReadDictionary(INGlobalPath())[@"thermalPowerMode"];
  if (!INCustomCPUValidMode(saved)) return NO;
 }
 NSDictionary *intent=INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent]);
 NSString *request=intent ? intent[@"mode"] : prefs[@"homeCPUMode"];
 if (INCustomCPUValidMode(request)) saved=request;
 if (![state[@"defaultMode"] isEqual:saved]) {
  if (![@{@"defaultMode":saved} writeToFile:INStatePath() atomically:YES]) return NO;
 }
 inDefault=saved;inCaptured=YES;return YES;
}
// Port of ScreenCore Helper drawer76 actual-cloud-source/SCHInsulation76.inc IN76Write.
// Extend validation to original off mode. Always fresh merge one key and read back.
static BOOL INWriteGlobalMode(NSString *target, NSString *manualRevision) {
 NSDictionary *fresh=INReadDictionary(INGlobalPath());
 NSDictionary *intent=INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent]);
 BOOL resume=manualRevision.length && [intent[@"revision"] isEqual:manualRevision] && [intent[@"source"] isEqual:@"arc"] && [intent[@"mode"] isEqual:target];
 // New originals persist reset's stop flag. Automation must never undo an explicit
 // native-restore/reset; the original manual mode selector is the resume authority.
 if (!fresh || ([fresh[@"thermalOverridesSuspended"] boolValue] && !resume) || !INCustomCPUValidMode(target)) { return NO; }
 NSMutableDictionary *merged=[fresh mutableCopy];merged[@"thermalPowerMode"]=target;
 if (resume) merged[@"thermalOverridesSuspended"]=@NO;
 if (![merged writeToFile:INGlobalPath() atomically:YES]) { return NO; }
 if (![INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:target]) { return NO; }
 
 int token=NOTIFY_TOKEN_INVALID;uint32_t status=notify_register_check("com.doimty.insulation.runtimeState",&token);
 if (status==NOTIFY_STATUS_OK) {
  status=notify_set_state(token,0x494e535500000000ULL);
  uint32_t posted=notify_post("com.doimty.insulation.runtimeState");
  if (status==NOTIFY_STATUS_OK)status=posted;notify_cancel(token);
 }
 
 // On libnotify failure retry before sending the restart chain (avoid repeated restarts).
 if (status!=NOTIFY_STATUS_OK)return NO;
 CFNotificationCenterRef center=CFNotificationCenterGetDarwinNotifyCenter();
 CFNotificationCenterPostNotification(center,CFSTR("com.doimty.insulation-executePuppetEvent"),NULL,NULL,true);
 CFNotificationCenterPostNotification(center,CFSTR("com.doimty.insulation-restartThermalMonitor"),NULL,NULL,true);
 return YES; // CF API has no ACK.
}
static BOOL INWriteGlobal(NSString *target) { return INWriteGlobalMode(target,nil); }
static NSString *inResumeSeen, *inResumePending;
static void INManualResumeStart(void) { inResumeSeen=INCurrentRevision(); }
static void INManualResume(void) {
 NSString *revision=INCurrentRevision();
 if (![revision isEqual:inResumeSeen]) {
  inResumeSeen=revision; inResumePending=revision;
  inPending=nil; inFailures=0; // invalidate old queued automatic/backoff state
 }
 if (!inResumePending.length) return;
 NSDictionary *intent=INManualRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent]);
 NSDictionary *native=INReadDictionary(INGlobalPath());
 if (![intent[@"source"] isEqual:@"arc"] || ![native[@"thermalOverridesSuspended"] boolValue]) {inResumePending=nil;return;}
 // Resume is an explicit tap, independent of automation master or charging policy.
 // After it, normal rules (including charging exemption) still arbitrate unchanged.
 if (INWriteGlobalMode(intent[@"mode"],inResumePending)) inResumePending=nil;
}
static void INSubmit(NSString *target) {
 if (!inCaptured || !INCustomCPUValidMode(target))return;
 inPending=target;
 inDecisionRevision=INCurrentRevision();
 if (inCommitQueued)return;
 inCommitQueued=YES;
 // Latest-only coalescing; one owning queue and bounded backoff for failed writes.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  inCommitQueued=NO;NSString *wanted=inPending;
  // A manual tap after the scene/battery pass invalidates the entire old decision,
  // not just its default. Re-evaluate suppression and visibility from fresh inputs.
  if (![inDecisionRevision isEqual:INCurrentRevision()]) {inPending=nil; INQueueEvaluation(); return;}
  // Default and automatic targets may have identical mode strings. Do not infer
  // decision provenance from equality. A revision change invalidates either above.
  if (!INCustomCPUValidMode(wanted)) return;
  NSTimeInterval now=NSDate.date.timeIntervalSince1970;
  if (inFailures && now-inLastAttempt<MIN(30.0,(double)(1u<<MIN(inFailures,4u)) ))return;
  NSString *disk=INReadDictionary(INGlobalPath())[@"thermalPowerMode"];
  if ([wanted isEqual:inLastCommitted] && [disk isEqual:wanted])return;
  // At cold startup no need to restart if the saved global is already the desired default.
  if (!inLastCommitted && !inFailures && [disk isEqual:wanted]) {inLastCommitted=wanted;return;}
  inLastAttempt=now;
  if (INWriteGlobal(wanted)) {inLastCommitted=wanted;inFailures=0;}
  else if(inFailures<8)++inFailures;
  
 });
}
