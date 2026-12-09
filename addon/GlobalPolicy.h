#pragma once
#import "CustomCPUPreferences.h"
#import "ManualIntent.h"
#import <CoreFoundation/CoreFoundation.h>
// Observer owns this coordinator on SpringBoard main queue. UI never writes state.
static NSString *INGlobalPath(void) {
 return [[INCustomCPUPlistPath() stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"com.doimty.insulation-prefs.plist"];
}

static NSDictionary *INReadDictionary(NSString *path) {
 id d=[NSDictionary dictionaryWithContentsOfFile:path];return [d isKindOfClass:NSDictionary.class]?d:nil;
}
static NSString *inDefault, *inPending, *inLastCommitted;
static NSDictionary *inPendingIntent;
static NSString *inPendingHome;
static BOOL inCommitQueued, inCaptured;
static NSTimeInterval inLastAttempt;
static unsigned inFailures;
// Dedicated state survives SpringBoard exit/restart. Never recapture a temporary global.
static BOOL INPrepareDefault(NSDictionary *prefs) {
 if(!prefs)return NO;
 NSDictionary *state=[prefs[@"appmode6State"] isKindOfClass:NSDictionary.class]?prefs[@"appmode6State"]:nil;
 NSString *saved=state[@"defaultMode"];

 
 if (!INCustomCPUValidMode(saved)) {
  NSDictionary *intent=INManualSnapshot(prefs);
  saved=intent[@"mode"] ?: prefs[@"homeCPUMode"];
 }
 if (!INCustomCPUValidMode(saved)) {
  saved=INReadDictionary(INGlobalPath())[@"thermalPowerMode"];
  if (!INCustomCPUValidMode(saved)) return NO;
 }
 NSDictionary *intent=INManualSnapshot(prefs);
 NSString *request=intent ? intent[@"mode"] : prefs[@"homeCPUMode"];
 if (INCustomCPUValidMode(request)) saved=request;
 if (![state[@"defaultMode"] isEqual:saved]) {
  __block BOOL stale=NO;
  if (!INCustomCPUUpdate(^(NSMutableDictionary *store){
   id liveIntent=INManualSnapshot(store), liveHome=store[@"homeCPUMode"];
   id home=prefs[@"homeCPUMode"];
   id liveState=[store[@"appmode6State"] isKindOfClass:NSDictionary.class]?store[@"appmode6State"]:nil;
   if(!((liveIntent==intent)||[liveIntent isEqual:intent]) ||
      !((liveHome==home)||[liveHome isEqual:home]) ||
      !((liveState==state)||[liveState isEqual:state])) {stale=YES;return;}
   NSMutableDictionary *next=liveState?[liveState mutableCopy]:[NSMutableDictionary dictionary];
   next[@"defaultMode"]=saved;store[@"appmode6State"]=next;
  }) || stale) return NO;
 }
 inDefault=saved;inCaptured=YES;return YES;
}
// Native 0.1.43.5 execute notification. Automation never clears suspension.
// Extend validation to original off mode. Always fresh merge one key and read back.
static BOOL INWriteGlobal(NSString *target) {
 NSDictionary *fresh=INReadDictionary(INGlobalPath());
 // New originals persist reset's stop flag. Automation must never undo an explicit
 // native-restore/reset; the original manual mode selector is the resume authority.
 if (!fresh || [fresh[@"thermalOverridesSuspended"] boolValue] || !INCustomCPUValidMode(target)) { return NO; }
 NSMutableDictionary *merged=[fresh mutableCopy];merged[@"thermalPowerMode"]=target;
 if (![merged writeToFile:INGlobalPath() atomically:YES]) { return NO; }
 if (![INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:target]) { return NO; }
 
 CFNotificationCenterRef center=CFNotificationCenterGetDarwinNotifyCenter();
 CFNotificationCenterPostNotification(center,CFSTR("com.doimty.insulation-executePuppetEvent"),NULL,NULL,true);

 return YES; // CF API has no ACK.
}
static void INQueueEvaluation(void);
static void INSubmitSnapshot(NSString *target, NSDictionary *snapshot) {
 if (!inCaptured || !INCustomCPUValidMode(target))return;
 inPending=target;
 inPendingIntent=INManualSnapshot(snapshot);inPendingHome=snapshot[@"homeCPUMode"];
 if (inCommitQueued)return;
 inCommitQueued=YES;
 // Latest-only coalescing; one owning queue and bounded backoff for failed writes.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  inCommitQueued=NO;NSString *wanted=inPending;
  NSDictionary *fresh=INStoreRead([INCustomCPUPlistPath() stringByDeletingLastPathComponent]);
  if(!fresh)return;
  NSDictionary *intent=INManualSnapshot(fresh);
  BOOL sameIntent=(intent==inPendingIntent)||[intent isEqual:inPendingIntent];
  id home=fresh[@"homeCPUMode"];
  if(!sameIntent || !((home==inPendingHome)||[home isEqual:inPendingHome])) {
   inPending=nil;INQueueEvaluation();return;
  }
  if ([wanted isEqual:inDefault]) { if(!INPrepareDefault(fresh))return; wanted=inDefault; }
  if (!INCustomCPUValidMode(wanted)) return;
  NSTimeInterval now=NSDate.date.timeIntervalSince1970;
  if (inFailures && now-inLastAttempt<MIN(30.0,(double)(1u<<MIN(inFailures,4u)) ))return;
  NSString *disk=INReadDictionary(INGlobalPath())[@"thermalPowerMode"];
  if ([wanted isEqual:inLastCommitted] && [disk isEqual:wanted])return;
  // At cold startup no need to restart if the saved global is already the desired default.
  if (!inLastCommitted && !inFailures && [disk isEqual:wanted]) {inLastCommitted=wanted;return;}
  inLastAttempt=now;
  if (INWriteGlobal(wanted)) {inLastCommitted=wanted;inFailures=0;INQueueEvaluation();}
  else if(inFailures<8)++inFailures;
  
 });
}
