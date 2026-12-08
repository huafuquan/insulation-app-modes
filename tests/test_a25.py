from pathlib import Path
import sys,subprocess,tempfile,unittest
R=Path(__file__).resolve().parents[1]
class A25(unittest.TestCase):
 def test_order_and_scope(self):
  s=(R/'addon/UI.m').read_text()
  for title in ['充电解除所有限制条件','始终开启系统省电模式','低频自动开启省电模式','系统锁屏自动开启模式','系统通话自动开启模式']:self.assertIn(title,s)
  self.assertIn('path.row==3 || path.row==4',s)
  s=(R/'addon/LPMPolicy.h').read_text();self.assertNotIn('if ([native[@"thermalOverridesSuspended"] boolValue]) return;',s)
  s=(R/'addon/Observer.mm').read_text();self.assertIn('if (inCommitQueued)',s);self.assertIn('500*NSEC_PER_MSEC',s)
 def test_production_transitions(self):
  if sys.platform!='darwin':self.skipTest('macOS Foundation CI required')
  h=(R/'addon/GlobalPolicy.h').read_text().replace('#import "CustomCPUPreferences.h"','')
  pre=r'''#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import "ManualIntent.h"
#include <assert.h>
static NSString *directory;
static int queued;
static void INQueueEvaluation(void){queued++;}
static NSString *INCustomCPUPlistPath(void){return [directory stringByAppendingPathComponent:@"custom.plist"];}
static NSDictionary *INCustomCPURead(void){return @{};}
static BOOL INCustomCPUValidMode(id m){return [@[@"off",@"lowPower",@"fullPower"] containsObject:m ?: @""];}
'''
  body=r'''
static NSDictionary *native(void){return INReadDictionary(INGlobalPath());}
static void seed(BOOL suspended){assert(([@{@"thermalPowerMode":@"fullPower",@"thermalOverridesSuspended":@(suspended),@"cpu":@YES,@"gpu":@NO,@"unrelated":@42} writeToFile:INGlobalPath() atomically:YES]));}
int main(){@autoreleasepool{
 directory=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 assert([[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil]);
 seed(YES);assert(INManualWrite(directory,@"fullPower",@"arc"));INManualResumeStart();
 INManualResume();assert([native()[@"thermalOverridesSuspended"] boolValue]); // old intent never resumes
 assert(!INWriteGlobal(@"lowPower")); // automatic cannot resume
 assert(INManualWrite(directory,@"lowPower",@"arc"));INManualResume();
 assert(![native()[@"thermalOverridesSuspended"] boolValue]);assert([native()[@"thermalPowerMode"] isEqual:@"lowPower"]);
 assert([native()[@"cpu"] boolValue] && ![native()[@"gpu"] boolValue] && [native()[@"unrelated"] isEqual:@42]);
 seed(YES);INManualResume();assert([native()[@"thermalOverridesSuspended"] boolValue]); // same revision doesn't revive reset
 assert(INManualWrite(directory,@"fullPower",@"home"));INManualResume();assert([native()[@"thermalOverridesSuspended"] boolValue]);
 assert(INManualWrite(directory,@"fullPower",@"arc"));INManualResume();assert(![native()[@"thermalOverridesSuspended"] boolValue]);
 // ARC writes intent first: pending automatic target must not survive that gap.
 inCaptured=YES;inDefault=@"fullPower";INSubmit(@"lowPower");
 assert(INManualWrite(directory,@"fullPower",@"arc"));
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,700*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  assert(queued==1);assert([native()[@"thermalPowerMode"] isEqual:@"fullPower"]);
  puts("PASS production writer: suspension, cold baseline, explicit ARC resume, fresh merge, revision race cancellation");exit(0);
 });dispatch_main();
}}
'''
  with tempfile.TemporaryDirectory() as t:
   p=Path(t)/'test.m';p.write_text(pre+h+body)
   subprocess.run(['xcrun','clang','-fobjc-arc','-fblocks','-framework','Foundation','-I'+str(R/'addon'),str(p),'-o',t+'/run'],check=True)
   subprocess.run([t+'/run'],check=True,timeout=15)
if __name__=='__main__':unittest.main(verbosity=2)
