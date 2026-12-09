from pathlib import Path
import subprocess,tempfile,sys
R=Path(__file__).resolve().parents[1]
policy=(R/'addon/LPMPolicy.h').read_text()
head=r'''#import <Foundation/Foundation.h>
#import <objc/message.h>
#include <dlfcn.h>
#include <assert.h>
static NSDictionary *prefs,*native;
static BOOL locked,known=YES,actual,failSetter;
static int calls;static NSTimeInterval clockNow;
static NSString *INChargingDefaultKey=@"chargingRestoreDefault";
typedef NS_ENUM(NSInteger,UIDeviceBatteryState){UIDeviceBatteryStateUnknown,UIDeviceBatteryStateUnplugged,UIDeviceBatteryStateCharging,UIDeviceBatteryStateFull};
@interface UIDevice:NSObject
@property UIDeviceBatteryState batteryState;
@property BOOL batteryMonitoringEnabled;
+(instancetype)currentDevice;
@end
@implementation UIDevice
+(instancetype)currentDevice{static UIDevice *d;if(!d)d=[self new];return d;}
@end
@interface TestProcessInfo:NSObject
+(instancetype)processInfo;
-(BOOL)lowPowerModeEnabled;
-(NSTimeInterval)systemUptime;
@end
@implementation TestProcessInfo
+(instancetype)processInfo{static id p;if(!p)p=[self new];return p;}
-(BOOL)lowPowerModeEnabled{return actual;}
-(NSTimeInterval)systemUptime{return clockNow;}
@end
@interface Manager:NSObject
-(BOOL)setPowerMode:(NSInteger)value fromSource:(id)source;
@end
@implementation Manager
-(BOOL)setPowerMode:(NSInteger)value fromSource:(id)source{assert([source isEqual:@"SpringBoard"]);calls++;if(!failSetter)actual=value;return !failSetter;}
@end
static Manager *manager;
static NSDictionary *INCustomCPURead(){return prefs;}
static NSString *INGlobalPath(){return @"native";}
static NSDictionary *INReadDictionary(NSString *p){return native;}
static const char *INType(const char *p){while(p&&*p&&strchr("rnNoORV",*p))p++;return p;}
static id INGet(id o,NSString *s){return [s isEqual:@"sharedInstance"]?manager:nil;}
static BOOL INFlag(id o,NSString *s,BOOL *k){*k=known;return locked;}
static void *fakeOpen(const char *s,int flags){assert(strstr(s,"LowPowerMode.framework"));return (void*)1;}
#define NSProcessInfo TestProcessInfo
#define dlopen fakeOpen
'''
end=r'''
int main(){@autoreleasepool{
manager=[Manager new];assert(INLPMSetterMatches(manager,@selector(setPowerMode:fromSource:)));
int count=0;for(unsigned bits=0;bits<128;bits++){
BOOL charge=bits&1,external=bits&2,always=bits&4,lock=bits&8,mode=bits&16,l=bits&32,low=bits&64;
prefs=@{@"chargingRestoreDefault":@(charge),@"lpmAlways":@(always),@"lpmLock":@(lock),@"lpmLowMode":@(mode)};
int want=charge&&external?0:always?1:!(lock||mode)?-1:((lock&&l)||(mode&&low));
assert(INLPMDecision(prefs,external,l,low)==want);count++;
}
UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;clockNow=100;
prefs=@{};actual=YES;calls=0;INLPMEvaluateSnapshot(prefs);assert(actual&&calls==0);actual=NO;INLPMEvaluateSnapshot(prefs);assert(!actual&&calls==0);
prefs=@{@"customCPUEnabled":@NO,@"lpmLock":@YES};native=@{@"thermalPowerMode":@"fullPower"};locked=YES;INLPMEvaluateSnapshot(prefs);assert(actual&&calls==1);locked=NO;INLPMEvaluateSnapshot(prefs);assert(!actual&&calls==2);
prefs=@{@"lpmLock":@YES,@"lpmLowMode":@YES};native=@{@"thermalPowerMode":@"lowPower"};clockNow++;INLPMEvaluateSnapshot(prefs);assert(actual);locked=YES;native=@{@"thermalPowerMode":@"fullPower"};clockNow++;INLPMEvaluateSnapshot(prefs);assert(actual);locked=NO;clockNow++;INLPMEvaluateSnapshot(prefs);assert(!actual);
prefs=@{@"lpmAlways":@YES,@"chargingRestoreDefault":@YES,@"customCPUEnabled":@NO};native=@{@"thermalPowerMode":@"lowPower",@"thermalOverridesSuspended":@YES};
for(int state=UIDeviceBatteryStateCharging;state<=UIDeviceBatteryStateFull;state++){actual=YES;UIDevice.currentDevice.batteryState=(UIDeviceBatteryState)state;clockNow++;INLPMEvaluateSnapshot(prefs);assert(!actual);}
UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;clockNow++;INLPMEvaluateSnapshot(prefs);assert(actual);int before=calls;for(int i=0;i<10;i++)INLPMEvaluateSnapshot(prefs);assert(calls==before);
actual=NO;failSetter=YES;clockNow+=100;INLPMEvaluateSnapshot(prefs);before=calls;INLPMEvaluateSnapshot(prefs);assert(calls==before);clockNow+=3;INLPMEvaluateSnapshot(prefs);assert(calls==before+1);failSetter=NO;clockNow+=100;INLPMEvaluateSnapshot(prefs);assert(actual);
prefs=@{};actual=YES;before=calls;INLPMEvaluateSnapshot(prefs);assert(actual&&calls==before);
printf("PASS %d exact production truth-table cases; dynamic lock/unlock OR, committed native mode, manual no-ownership, charging/full vs disabled/suspended, setter ABI/readback/dedupe/failure backoff\n",count);
}}
'''
if sys.platform!='darwin':raise SystemExit('Mac Foundation required')
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'test.mm';p.write_text(head+policy+end)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',t+'/run'],check=True)
 subprocess.run([t+'/run'],check=True)
