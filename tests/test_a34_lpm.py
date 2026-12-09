from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
old=(R/'tests/test_a32_lpm.py').read_text();head=old.split("head=r'''",1)[1].split("'''",1)[0]
extra=r'''
#import <objc/runtime.h>
#import "UnifiedStore.h"
static NSString *dir;static int posts,originalCalls;static BOOL writeFail;
static BOOL INCustomCPUUpdate(void (^b)(NSMutableDictionary *)) {if(writeFail)return NO;BOOL ok=INStoreTransaction(dir,b);if(ok){posts++;BOOL v;prefs=INStoreDisk(INStorePath(dir),&v);}return ok;}
@interface PSSpecifier:NSObject {@public id target;SEL setter;SEL getter;} @end
@implementation PSSpecifier @end
@interface BatteryUIController:NSObject @end
@implementation BatteryUIController @end
static void orig(id o,SEL s,id v,id p){originalCalls++;actual=[v boolValue];}
'''
body=r'''
int main(){@autoreleasepool {
 dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];[[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
 INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"unknown"]=@7;});posts=0;manager=[Manager new];clockNow=100;
 BatteryUIController *c=[BatteryUIController new];PSSpecifier *s=[PSSpecifier new];s->target=c;s->setter=NSSelectorFromString(@"setBatterySaverMode:withSpecifier:");s->getter=NSSelectorFromString(@"getBatterySaverMode:");INSettingsLPMOriginal=orig;
 INSettingsLPMSet(c,s->setter,@YES,s);assert([prefs[@"lpmAlways"] boolValue]&&posts==1&&originalCalls==1&&[prefs[@"unknown"] intValue]==7);
 INSettingsLPMSet(c,s->setter,@NO,s);assert(![prefs[@"lpmAlways"] boolValue]&&posts==2);
 // Invalid/non-interaction invocation cannot write, original still forwarded.
 INSettingsLPMSet(c,s->setter,@YES,nil);assert(posts==2&&originalCalls==3);s->getter=NULL;INSettingsLPMSet(c,s->setter,@YES,s);assert(posts==2);s->getter=NSSelectorFromString(@"getBatterySaverMode:");
 // Repeated explicit actions remain ordered; no stale asynchronous retry.
 for(int i=0;i<20;i++)INSettingsLPMSet(c,s->setter,@(i%2),s);assert([prefs[@"lpmAlways"] boolValue]);
 writeFail=YES;int n=posts;INSettingsLPMSet(c,s->setter,@NO,s);assert(posts==n&&[prefs[@"lpmAlways"] boolValue]);writeFail=NO;INSettingsLPMSet(c,s->setter,@NO,s);assert(![prefs[@"lpmAlways"] boolValue]);
 // Real production policy: charging temporary OFF, unplug restore, automatic OFF does not clear.
 INSettingsLPMSet(c,s->setter,@YES,s);INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"chargingRestoreDefault"]=@YES;});n=posts;
 native=@{@"thermalPowerMode":@"fullPower"};UIDevice.currentDevice.batteryState=UIDeviceBatteryStateCharging;INLPMEvaluateSnapshot(prefs);assert(!actual&&[prefs[@"lpmAlways"] boolValue]&&posts==n);
 UIDevice.currentDevice.batteryState=UIDeviceBatteryStateFull;INLPMEvaluateSnapshot(prefs);assert(!actual&&posts==n);
 UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;INLPMEvaluateSnapshot(prefs);assert(actual&&posts==n);actual=NO;clockNow++;INLPMEvaluateSnapshot(prefs);assert(actual&&[prefs[@"lpmAlways"] boolValue]&&posts==n);
 INSettingsLPMSet(c,s->setter,@NO,s);INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"lpmLock"]=@YES;d[@"lpmLowMode"]=@YES;});n=posts;locked=YES;INLPMEvaluateSnapshot(prefs);assert(actual&&![prefs[@"lpmAlways"] boolValue]&&posts==n);locked=NO;native=@{@"thermalPowerMode":@"lowPower"};INLPMEvaluateSnapshot(prefs);assert(actual&&posts==n);native=@{@"thermalPowerMode":@"fullPower"};INLPMEvaluateSnapshot(prefs);assert(!actual&&posts==n);
 // Concurrent unrelated writes use the exact directory-locked transaction.
 dispatch_apply(30,dispatch_get_global_queue(0,0),^(size_t i){assert(INStoreTransaction(dir,^(NSMutableDictionary *d){d[[NSString stringWithFormat:@"key%zu",i]]=@YES;}));});BOOL ok;NSDictionary *d=INStoreDisk(INStorePath(dir),&ok);assert(ok&&[d[@"unknown"] intValue]==7);for(int i=0;i<30;i++)assert((d[[NSString stringWithFormat:@"key%d",i]]));
 [[NSFileManager defaultManager] removeItemAtPath:dir error:NULL];puts("PASS exact a34 binding + a33 policy: user ON/OFF, invalid/repeated calls, failed write, charging/Full/unplug, automatic OFF, lock/low OR, concurrent directory transactions");
}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.mm';p.write_text(head+extra+(R/'addon/CustomCPUPreferences.h').read_text().split('// Explicit interaction only.',1)[1].split('\n',1)[1]+(R/'addon/SettingsLPMSync.h').read_text()+(R/'addon/LPMPolicy.h').read_text()+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-I'+str(R/'addon'),'-framework','Foundation',str(p),'-o',d+'/run'],check=True);subprocess.run([d+'/run'],check=True)
