from pathlib import Path
import unittest,sys,tempfile,subprocess
R=Path(__file__).resolve().parents[1]
class A26(unittest.TestCase):
 def test_menu_order(self):
  s=(R/'addon/UI.m').read_text()
  keys='@[@"lpmAlways",@"lpmLock",@"lpmLowMode",@"lpmRefresh",@"lpmAutoLock",@"lpmColor"]'
  self.assertEqual(s.count(keys),2)
  self.assertIn('@[@"始终开启系统省电模式",@"锁屏自动开启省电模式",@"低频自动开启省电模式",@"解除省电模式帧率限制",@"解除省电模式锁屏限制",@"隐藏省电模式电池颜色"]',s)
  self.assertIn('section == 0 ? 1 : section == 1 ? 6 : 4',s)
  self.assertIn('if(path.row==4) cell.detailTextLabel',s)
  self.assertIn('if(path.row==5) cell.detailTextLabel',s)
 def test_scope(self):
  v=(R/'addon/LPMVisual.m').read_text();self.assertNotIn('MCBatterySaverMode',v)
  self.assertIn('idleOrig(self,cmd,autoLock?NO:input)',v)
  self.assertNotIn('toggle.enabled=NO;cell.detailTextLabel.text', (R/'addon/UI.m').read_text())
 def test_actual_coordinator(self):
  if sys.platform!='darwin':self.skipTest('Foundation cloud test')
  # Compile actual INReload, INPublish, INSubmit and ManualIntent, not a Python model.
  ob=(R/'addon/Observer.mm').read_text()
  reload=ob[ob.index('static void INReload(void) {'):ob.index('static int INRank')]
  publish=ob[ob.index('static NSString *inEvaluationRevision;'):ob.index('static void INEvaluate(void)')]
  g=(R/'addon/GlobalPolicy.h').read_text().replace('#import "CustomCPUPreferences.h"','')
  pre='''#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import "ManualIntent.h"
#include <assert.h>
static NSString *directory,*inGlobal;static NSDictionary *inPrefs;static int reevaluations;
static void INQueueEvaluation(void){reevaluations++;}
static NSString *INCustomCPUPlistPath(void){return [directory stringByAppendingPathComponent:@"custom.plist"];}
static NSDictionary *INCustomCPURead(void){return @{ @"customCPUEnabled":@YES };}
static BOOL INCustomCPUValidMode(id m){return [@[@"off",@"lowPower",@"fullPower"] containsObject:m?:@""];}
'''
  body='''
static void native(NSString *m){assert(([@{@"thermalPowerMode":m,@"cpu":@YES,@"unrelated":@42} writeToFile:INGlobalPath() atomically:YES]));}
static void evaluate(unsigned code){inEvaluationRevision=INCurrentRevision();INReload();INPublish(code);}
int main(){@autoreleasepool{
 directory=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 assert([[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil]);
 native(@"fullPower");INManualResumeStart();evaluate(0);assert(!inCommitQueued);
 // ARC protocol broadcasts intent BEFORE writing native mode. Evaluate in that gap.
 assert(INManualWrite(directory,@"lowPower",@"arc"));evaluate(0);
 assert([inGlobal isEqual:@"lowPower"]);assert(!inCommitQueued);assert(!inPending);
 native(@"lowPower");evaluate(0);assert(!inCommitQueued);
 assert(INManualWrite(directory,@"fullPower",@"arc"));evaluate(0);native(@"fullPower");evaluate(0);assert(!inCommitQueued);
 // Queue an actual automatic rule, then ARC before the 350ms commit.
 evaluate(2);assert(inCommitQueued);
 assert(INManualWrite(directory,@"lowPower",@"arc"));evaluate(0);
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,450*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  // Simulate ARC's native commit later than the old automatic deadline.
  assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"fullPower"]);
  native(@"lowPower");evaluate(0);assert(!inPending);
  // Automatic entry and exit still restore the latest manual default.
  evaluate(3);
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,450*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"fullPower"]);
   evaluate(0);evaluate(0); // re-evaluation cannot cancel the pending restore
   dispatch_after(dispatch_time(DISPATCH_TIME_NOW,450*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
    assert([INReadDictionary(INGlobalPath())[@"thermalPowerMode"] isEqual:@"lowPower"]);
    evaluate(0);assert(!inPending || [inPending isEqual:@"lowPower"]);
    puts("PASS actual INReload/INPublish/INSubmit + ManualIntent: ON/no-rules, precommit notification, delayed ARC commit, queued invalidation, rule release");exit(0);
   });
  });
 });dispatch_main();
}}
'''
  with tempfile.TemporaryDirectory() as t:
   p=Path(t)/'run.m';p.write_text(pre+g+reload+publish+body)
   subprocess.run(['xcrun','clang','-fobjc-arc','-fblocks','-framework','Foundation','-I'+str(R/'addon'),str(p),'-o',t+'/run'],check=True)
   subprocess.run([t+'/run'],check=True,timeout=15)
if __name__=='__main__':unittest.main(verbosity=2)
