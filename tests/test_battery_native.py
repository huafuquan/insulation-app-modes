from pathlib import Path
import sys,subprocess,tempfile
R=Path(__file__).resolve().parents[1]
if sys.platform!='darwin':
 print('SKIP macOS Foundation battery integration on non-Darwin');sys.exit()
s=r'''#import <Foundation/Foundation.h>
#import "ManualIntent.h"
#include <assert.h>
static NSString *dir;
static NSString *INCustomCPUPlistPath(void){return [dir stringByAppendingPathComponent:@"prefs.plist"];}
static NSDictionary *INReadDictionary(NSString *p){return [NSDictionary dictionaryWithContentsOfFile:p];}
static BOOL INCustomCPUValidMode(id m){return [@[@"off",@"lowPower",@"fullPower"] containsObject:m ?: @""];}
static NSString *INLowBatteryModeKey=@"lowBatteryMode",*INBatteryModeKey=@"batteryMode",*INLowBatteryThresholdKey=@"lowBatteryThreshold",*INCustomCPUEnabledKey=@"customCPUEnabled";
static NSInteger INRuleThreshold(NSDictionary *p,NSString *k){return [p[k] integerValue];}
static NSInteger INBatteryThreshold(NSDictionary *p){return [p[@"batteryThreshold"] integerValue];}
#import "BatteryManual.h"
int main(){@autoreleasepool{
 dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 assert([[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]);
 NSMutableDictionary *p=[@{@"customCPUEnabled":@YES,@"batteryMode":@"fullPower",@"batteryThreshold":@80,@"lowBatteryMode":@"lowPower",@"lowBatteryThreshold":@20} mutableCopy];
 assert(INManualWrite(dir,@"off",@"arc"));
 INBatteryStart();INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high); // historical baseline
 assert(INManualWrite(dir,@"lowPower",@"arc"));INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);
 NSString *seen=inBatteryRevision;
 inBatteryCycle=(INBatteryCycle){0};inBatteryRevision=nil;INBatteryStart();
 assert([seen isEqual:inBatteryRevision]);INBatteryUpdate(p,.9f);assert(inBatteryCycle.high); // restart retains interval
 INBatteryUpdate(p,.8f);assert(!inBatteryCycle.high);INBatteryUpdate(p,.79f);assert(!inBatteryCycle.high);INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high);
 // Write while observer is down is not swallowed by restored baseline.
 assert(INManualWrite(dir,@"off",@"original-cc"));INBatteryStart();INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);
 p[@"batteryMode"]=@"off";INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high);
 assert(INManualWrite(dir,@"lowPower",@"home"));INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);
 [p removeObjectForKey:@"batteryMode"];INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high);
 p[@"batteryMode"]=@"fullPower";INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high);
 // First-start baseline captured before async first evaluation preserves new write.
 [[NSFileManager defaultManager] removeItemAtPath:INBatteryStatePath() error:nil];
 inBatteryCycle=(INBatteryCycle){0};INBatteryStart();assert(INManualWrite(dir,@"lowPower",@"arc"));INBatteryUpdate(p,.9f);assert(inBatteryCycle.high);
 // No new revision means automatic decisions cannot start suppression.
 INBatteryUpdate(p,.79f);INBatteryUpdate(p,.9f);assert(!inBatteryCycle.high);
 [[NSFileManager defaultManager] removeItemAtPath:dir error:nil];
 puts("PASS production BatteryManual + ManualIntent: historical baseline, new startup event, ARC/home/CC revision, restart, offline event, mode edit/disable, automatic no-event");
}}
'''
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'test.m';p.write_text(s)
 subprocess.run(['xcrun','clang','-fobjc-arc','-framework','Foundation','-I'+str(R/'addon'),str(p),'-o',t+'/test'],check=True)
 subprocess.run([t+'/test'],check=True)
