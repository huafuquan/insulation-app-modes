from pathlib import Path
import subprocess,tempfile,sys
R=Path(__file__).resolve().parents[1]
u=(R/'addon/UI.m').read_text();donor=u.split('@implementation INCPUEntryCell',1)[1].split('@end',1)[0]
assert '[super ' not in donor
assert '@interface INCPUEntryCell : UITableViewCell' in u
assert '__attribute__((constructor))' not in u
assert 'Preferences' not in (R/'tools/build-macos.sh').read_text().split('xcrun clang++ -target',1)[1].split('cp ',1)[0]
if sys.platform!='darwin':raise SystemExit('Mac required for production execution')
s=r'''#import <Foundation/Foundation.h>
#import "ManualIntent.h"
#include <assert.h>
#include <sys/wait.h>
static NSString *dir;
static NSString *INCustomCPUPlistPath(){return INStorePath(dir);}
static NSDictionary *INCustomCPURead(){return INStoreRead(dir);}
static BOOL INCustomCPUUpdate(void(^b)(NSMutableDictionary *)){return INStoreTransaction(dir,b);}
static BOOL INCustomCPUValidMode(id m){return [@[@"off",@"lowPower",@"fullPower"] containsObject:m?:@""];}
static NSString *INLowBatteryModeKey=@"lowBatteryMode",*INBatteryModeKey=@"batteryMode",*INLowBatteryThresholdKey=@"lowBatteryThreshold",*INCustomCPUEnabledKey=@"customCPUEnabled";
static NSInteger INRuleThreshold(NSDictionary *p,NSString *k){return [p[k] integerValue];}
static NSInteger INBatteryThreshold(NSDictionary *p){return [p[@"batteryThreshold"] integerValue];}
#import "BatteryManual.h"
int main(int argc,char **argv){@autoreleasepool{
 dir=@(argv[1]);
 if(argc>2){int role=atoi(argv[2]);for(int i=0;i<100;i++){
  if(role==0)assert(INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"UIRules"]=@(i);d[@"customCPUEnabled"]=@YES;}));
  if(role==1)assert(INBatterySave((INBatteryCycle){true,false,20,80},[NSString stringWithFormat:@"%d",i],@"lowPower",@"fullPower"));
  if(role==2)assert(INManualWrite(dir,@"off",@"arc"));
 }return 0;}
 NSFileManager *fm=NSFileManager.defaultManager;assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]);
 NSString *old=[dir stringByAppendingPathComponent:@"com.doimty.insulation-customcpu.plist"];
 assert(([@{@"unknown":@{@"future":@7},@"customCPUEnabled":@NO} writeToFile:old atomically:YES]));
 NSString *state=[dir stringByAppendingPathComponent:@"com.doimty.insulation-appmode6-state.plist"];
 assert(([@{@"defaultMode":@"fullPower",@"unknownState":@8} writeToFile:state atomically:YES]));
 assert(INStoreTransaction(dir,^(NSMutableDictionary *d){d[@"customCPUEnabled"]=@YES;}));
 assert([INStoreRead(dir)[@"unknown"] isEqual:@{@"future":@7}]);
 assert([INStoreRead(dir)[@"appmode6State"][@"unknownState"] isEqual:@8]);
 assert([fm fileExistsAtPath:old]); // migration never deletes while old writers may exist
 pid_t children[3];for(int r=0;r<3;r++){children[r]=fork();assert(children[r]>=0);if(children[r]==0){char role[4];snprintf(role,sizeof(role),"%d",r);execl(argv[0],argv[0],argv[1],role,NULL);_exit(127);}}
 for(int r=0;r<3;r++){int status;assert(waitpid(children[r],&status,0)>0);assert(WIFEXITED(status)&&WEXITSTATUS(status)==0);}
 NSDictionary *d=INStoreRead(dir);assert([d[@"UIRules"] isEqual:@99]);assert([d[@"batteryCycleV1"][@"revision"] isEqual:@"99"]);assert([d[@"manualIntentV1"][@"source"] isEqual:@"arc"]);assert([d[@"unknown"] isEqual:@{@"future":@7}]);
 for(int i=0;i<5;i++)assert(INStoreRead(dir));assert([INStoreRead(dir)[@"customCPUEnabled"] boolValue]);
 NSMutableDictionary *rules=[@{@"customCPUEnabled":@YES,@"batteryMode":@"fullPower",@"batteryThreshold":@80,@"lowBatteryMode":@"lowPower",@"lowBatteryThreshold":@20} mutableCopy];
 INBatteryStart();INBatteryUpdate(rules,.79f);assert(INManualWrite(dir,@"off",@"arc"));INBatteryUpdate(rules,.9f);assert(inBatteryCycle.high);NSString *seen=inBatteryRevision;inBatteryRevision=nil;INBatteryStart();assert([inBatteryRevision isEqual:seen]);INBatteryUpdate(rules,.8f);assert(!inBatteryCycle.high);
 // A corrupt final file is never overwritten, nor are any legacy sources deleted.
 assert([@"broken" writeToFile:INStorePath(dir) atomically:YES encoding:NSUTF8StringEncoding error:nil]);assert(!INStoreTransaction(dir,^(NSMutableDictionary *x){x[@"bad"]=@YES;}));assert([fm fileExistsAtPath:old]);
 assert([fm removeItemAtPath:INStorePath(dir) error:nil]);assert([fm createDirectoryAtPath:INStorePath(dir) withIntermediateDirectories:NO attributes:nil error:nil]);assert(!INManualWrite(dir,@"off",@"failure"));assert([fm fileExistsAtPath:old]);
 [fm removeItemAtPath:dir error:nil];puts("PASS a31 real production transactions: 3 exec processes x100, UI/battery/ARC no loss, migration twice/new wins/unknown keys, readback, corrupt/write failure retention, real battery suppression/restart; donor no super");
}}
'''
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'test.mm';p.write_text(s)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation','-I'+str(R/'addon'),str(p),'-o',t+'/run'],check=True)
 subprocess.run([t+'/run',t+'/preferences'],check=True)
