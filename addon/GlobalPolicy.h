#pragma once
#import "CustomCPUPreferences.h"
#import "DiagnosticState.h"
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
// Dedicated state survives SpringBoard exit/restart. Never recapture a temporary global.
static BOOL INPrepareDefault(NSDictionary *prefs) {
 NSDictionary *state=INReadDictionary(INStatePath());
 if (!state && [[NSFileManager defaultManager] fileExistsAtPath:INStatePath()]) return NO;
 NSString *saved=state[@"defaultMode"];
 BOOL enabled=[prefs[INCustomCPUEnabledKey] respondsToSelector:@selector(boolValue)] && [prefs[INCustomCPUEnabledKey] boolValue];
 if (!INCustomCPUValidMode(saved) && !enabled && !INCustomCPUValidMode(prefs[@"defaultMode"])) return NO;
 if (!INCustomCPUValidMode(saved)) {
  saved=INReadDictionary(INGlobalPath())[@"thermalPowerMode"];
  if (!INCustomCPUValidMode(saved)) return NO;
 }
 NSString *request=prefs[@"defaultMode"];
 if (INCustomCPUValidMode(request)) saved=request;
 if (![state[@"defaultMode"] isEqual:saved]) {
  if (![@{@"defaultMode":saved} writeToFile:INStatePath() atomically:YES]) return NO;
 }
 inDefault=saved;inCaptured=YES;return YES;
}
// Port of ScreenCore Helper drawer76 actual-cloud-source/SCHInsulation76.inc IN76Write.
// Extend validation to original off mode. Always fresh merge one key and read back.
static BOOL INWriteGlobal(NSString *target) {
 NSDictionary *fresh=INReadDictionary(INGlobalPath());
 if (!fresh || !INCustomCPUValidMode(target)) { INDiagValue("writeStatus",1);return NO; }
 NSMutableDictionary *merged=[fresh mutableCopy];merged[@"thermalPowerMode"]=target;
 if (![merged writeToFile:INGlobalPath() atomically:YES]) { INDiagValue("writeStatus",2);return NO; }
 if (![INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:target]) { INDiagValue("writeStatus",3);return NO; }
 INDiagValue("writeStatus",0);
 int token=NOTIFY_TOKEN_INVALID;uint32_t status=notify_register_check("com.doimty.insulation.runtimeState",&token);
 if (status==NOTIFY_STATUS_OK) {
  status=notify_set_state(token,0x494e535500000000ULL);
  uint32_t posted=notify_post("com.doimty.insulation.runtimeState");
  if (status==NOTIFY_STATUS_OK)status=posted;notify_cancel(token);
 }
 INDiagValue("notifyStatus",status);
 // On libnotify failure retry before sending the restart chain (avoid repeated restarts).
 if (status!=NOTIFY_STATUS_OK)return NO;
 CFNotificationCenterRef center=CFNotificationCenterGetDarwinNotifyCenter();
 CFNotificationCenterPostNotification(center,CFSTR("com.doimty.insulation-executePuppetEvent"),NULL,NULL,true);
 CFNotificationCenterPostNotification(center,CFSTR("com.doimty.insulation-restartThermalMonitor"),NULL,NULL,true);
 INDiagValue("submittedAt",time(NULL));return YES; // CF API has no ACK.
}
static void INSubmit(NSString *target) {
 if (!inCaptured || !INCustomCPUValidMode(target))return;
 inPending=target;
 if (inCommitQueued)return;
 inCommitQueued=YES;
 // Latest-only coalescing; one owning queue and bounded backoff for failed writes.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  inCommitQueued=NO;NSString *wanted=inPending;
  NSTimeInterval now=NSDate.date.timeIntervalSince1970;
  if (inFailures && now-inLastAttempt<MIN(30.0,(double)(1u<<MIN(inFailures,4u)) ))return;
  NSString *disk=INReadDictionary(INGlobalPath())[@"thermalPowerMode"];
  if ([wanted isEqual:inLastCommitted] && [disk isEqual:wanted])return;
  // At cold startup no need to restart if the saved global is already the desired default.
  if (!inLastCommitted && !inFailures && [disk isEqual:wanted]) {inLastCommitted=wanted;return;}
  inLastAttempt=now;
  if (INWriteGlobal(wanted)) {inLastCommitted=wanted;inFailures=0;}
  else if(inFailures<8)++inFailures;
  INDiagValue("failures",inFailures);
 });
}
