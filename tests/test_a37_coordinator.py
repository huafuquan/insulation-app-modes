from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
g=(R/'addon/GlobalPolicy.h').read_text().replace('#import "CustomCPUPreferences.h"','')
head=r'''#import <Foundation/Foundation.h>
#import "ManualIntent.h"
#include <assert.h>
static NSString *dir;
static NSString *INCustomCPUPlistPath(){return INStorePath(dir);}
static BOOL INCustomCPUValidMode(id m){return [m isKindOfClass:NSString.class]&&[@[@"off",@"lowPower",@"fullPower"] containsObject:m];}
static BOOL INCustomCPUUpdate(void (^b)(NSMutableDictionary *)){return INStoreTransaction(dir,b);}
static void (^delayed)(void);static int evaluations,notifications;
static void after(dispatch_time_t t,dispatch_queue_t q,void (^b)(void)){(void)t;(void)q;delayed=[b copy];}
#define dispatch_after after
#define CFNotificationCenterPostNotification(c,n,o,d,b) (++notifications)
'''
body=r'''
static void INQueueEvaluation(void){evaluations++;}
static void reset(){
 INCancelPending();inPrefsInvalid=YES;inPendingSnapshot=nil;
 inDefault=nil;inPending=nil;inLastCommitted=nil;inPendingIntent=nil;inPendingHome=nil;inCommitQueued=NO;inCaptured=NO;inFailures=0;inLastAttempt=0;delayed=nil;evaluations=notifications=0;
 assert(([@{@"thermalPowerMode":@"off",@"unknown":@7,@"cpu":@YES,@"gpu":@NO} writeToFile:INGlobalPath() atomically:YES]));
 assert(([@{@"insulationHelperStoreProtocol":@31,@"homeCPUMode":@"off",@"appmode6State":@{@"defaultMode":@"off"}} writeToFile:INStorePath(dir) atomically:YES]));
}
static void fire(){assert(delayed);void (^b)(void)=delayed;delayed=nil;b();}
int main(){@autoreleasepool{
 dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];NSFileManager *fm=NSFileManager.defaultManager;assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
 reset();NSDictionary *p=INStoreRead(dir);assert(INPrepareDefault(p));INSubmitSnapshot(@"fullPower",p);assert(inCommitQueued);fire();assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"fullPower"]&&notifications==1);assert([INReadDictionary(INGlobalPath())[@"unknown"] isEqual:@7]);
 INSubmitSnapshot(@"fullPower",INStoreRead(dir));fire();assert(notifications==1);
 // Exit restores default; native suspension remains authoritative.
 INSubmitSnapshot(inDefault,INStoreRead(dir));fire();assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"off"]);
 NSMutableDictionary *n=[INReadDictionary(INGlobalPath()) mutableCopy];n[@"thermalOverridesSuspended"]=@YES;[n writeToFile:INGlobalPath() atomically:YES];assert(!INWriteGlobal(@"fullPower"));assert([INReadDictionary(INGlobalPath())[@"thermalOverridesSuspended"] boolValue]);
 reset();p=INStoreRead(dir);assert(INPrepareDefault(p));INSubmitSnapshot(@"fullPower",p);assert(INManualWrite(dir,@"lowPower",@"arc"));fire();assert(evaluations==1&&notifications==0);assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"off"]);
 assert(INPrepareDefault(INStoreRead(dir)));assert([inDefault isEqual:@"lowPower"]);INSubmitSnapshot(inDefault,INStoreRead(dir));fire();assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"lowPower"]);
 // Repeating the same manual mode still invalidates older pending automation.
 p=INStoreRead(dir);INSubmitSnapshot(@"fullPower",p);int before=evaluations;assert(INManualWrite(dir,@"lowPower",@"arc"));fire();assert(evaluations==before+1);assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"lowPower"]);
 reset();p=INStoreRead(dir);assert(INPrepareDefault(p));INSubmitSnapshot(@"fullPower",p);assert(INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"homeCPUMode"]=@"lowPower";}));fire();assert(evaluations==1&&notifications==0);
 // Latest-only pending target and fresh merge keep original switches and unknown data.
 reset();p=INStoreRead(dir);assert(INPrepareDefault(p));INSubmitSnapshot(@"lowPower",p);INSubmitSnapshot(@"fullPower",p);fire();assert(notifications==1);assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"fullPower"]);assert(![INReadDictionary(INGlobalPath())[@"gpu"] boolValue]);
 // Same snapshot/target does not restart the one-shot commit; obsolete work is canceled.
 reset();p=INStoreRead(dir);assert(INPrepareDefault(p));INSubmitSnapshot(@"lowPower",p);dispatch_block_t old=inCommitTask;unsigned long long gen=inCommitGeneration;
 for(int i=0;i<1000;i++)INSubmitSnapshot(@"lowPower",p);assert(inCommitTask==old && inCommitGeneration==gen);
 INSubmitSnapshot(@"fullPower",p);assert(dispatch_block_testcancel(old));old();assert(notifications==0);fire();assert(notifications==1);
 // A non-manual application-rule change also invalidates a pending decision.
 reset();p=INStoreRead(dir);assert(INPrepareDefault(p));INSubmitSnapshot(@"fullPower",p);inPrefsInvalid=NO;
 assert(INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"customCPUModes"]=@{@"a":@"lowPower"};}));fire();assert(evaluations==1 && notifications==0 && inPrefsInvalid);
 // Disabled path cancels an outstanding task without a write or execution notification.
 reset();p=INStoreRead(dir);assert(INPrepareDefault(p));INSubmitSnapshot(@"fullPower",p);old=inCommitTask;INCancelPending();assert(dispatch_block_testcancel(old));old();assert(notifications==0 && !inCommitQueued);
 [fm removeItemAtPath:dir error:NULL];puts("PASS exact a37: 1000 duplicate snapshots coalesce, obsolete/disabled work canceled, full fresh configuration invalidates; exact coordinator: default/exit/reentry/latest-only; fresh native merge/suspension; ARC manual/default/repeated-revision invalidates delayed automation; no bounce in tested ordering");
}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.mm';p.write_text(head+g+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-I'+str(R/'addon'),'-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
