from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
head=r'''#import <Foundation/Foundation.h>
#import <objc/message.h>
#include <assert.h>
#include <string.h>
#include <math.h>
static NSDictionary *fixture,*inPrefs;static NSString *inGlobal,*inPending,*published;
static BOOL inQueued,inWasEnabled,inDidEvaluate,inCallNeeded;static int scans,refreshes,lpm;
typedef NS_ENUM(NSInteger,UIDeviceBatteryState){UIDeviceBatteryStateUnknown,UIDeviceBatteryStateUnplugged,UIDeviceBatteryStateCharging,UIDeviceBatteryStateFull};
@interface UIDevice:NSObject
@property float batteryLevel;@property UIDeviceBatteryState batteryState;
+(instancetype)currentDevice;
@end
@implementation UIDevice
+(instancetype)currentDevice{static id d;if(!d)d=[UIDevice new];return d;}
@end
@interface SBLockScreenManager:NSObject
@property BOOL isUILocked;
+(instancetype)sharedInstance;
@end
@implementation SBLockScreenManager
+(instancetype)sharedInstance{static id d;if(!d)d=[SBLockScreenManager new];return d;}
@end
@interface INCallState:NSObject
@property BOOL known;@property BOOL connected;
-(void)refresh;
@end
@implementation INCallState
-(void)refresh{refreshes++;}
@end
static INCallState *inCallState;
@interface UIApplicationSceneSpecification:NSObject @end
@implementation UIApplicationSceneSpecification @end
@interface Process:NSObject
@property NSString *bundleIdentifier;
@end
@implementation Process @end
@interface Scene:NSObject
@property Process *clientProcess;
@property UIApplicationSceneSpecification *specification;
@property BOOL isValid,accessibilitySceneOwnerIsAUIApplication,accessibilitySceneBelongsToTheSystemApp,accessibilityIsSceneOnMainScreen,accessibilitySceneIsForegroundVisible,accessibilityIsSceneOccluded;
@end
@implementation Scene @end
static NSArray *scenes;
@interface FBSceneManager:NSObject
+(instancetype)sharedInstance;
-(void)enumerateScenesWithBlock:(void (^)(id,BOOL *))b;
@end
@implementation FBSceneManager
+(instancetype)sharedInstance{static id d;if(!d)d=[FBSceneManager new];return d;}
-(void)enumerateScenesWithBlock:(void (^)(id,BOOL *))b{scans++;for(id s in scenes)b(s,NULL);}
@end
static NSDictionary *INCustomCPURead(){return fixture;}
static NSDictionary *INStoreRead(NSString *d){return fixture;}
static NSString *INCustomCPUPlistPath(){return @"/test/hua.insulationhelper.plist";}
static void INReload(){inPrefs=fixture;inGlobal=fixture[@"homeCPUMode"]?:@"off";}
static void INInstallManualCC(){}
static void INCancelPending(){inPending=nil;}
static struct {BOOL low,high;} inBatteryCycle;
static void INBatteryUpdate(NSDictionary *p,float level){(void)p;(void)level;}
static void INLPMEvaluate(){lpm++;}
static void INLPMEvaluateSnapshot(NSDictionary *p){(void)p;lpm++;}
static void INSubmit(NSString *target){published=target;}
static void INSubmitSnapshot(NSString *target,NSDictionary *p){(void)p;published=target;}
'''
body=r'''
static Scene *scene(NSString *bundle){Scene *s=[Scene new];s.clientProcess=[Process new];s.clientProcess.bundleIdentifier=bundle;s.specification=[UIApplicationSceneSpecification new];s.isValid=YES;s.accessibilitySceneOwnerIsAUIApplication=YES;s.accessibilityIsSceneOnMainScreen=YES;s.accessibilitySceneIsForegroundVisible=YES;return s;}
int main(){@autoreleasepool{
 inCallState=[INCallState new];inCallState.known=YES;UIDevice.currentDevice.batteryLevel=0.5;UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;
 NSArray *modes=@[@"off",@"lowPower",@"fullPower"];
 for(NSString *def in modes)for(NSString *a in modes)for(NSString *b in modes)for(int locked=0;locked<2;locked++)for(int connected=0;connected<2;connected++)for(int charging=0;charging<2;charging++){
  fixture=@{@"customCPUEnabled":@YES,@"homeCPUMode":def,@"customCPUModes":@{@"a":a,@"b":b},@"callMode":@"lowPower",@"lockScreenMode":@"off",@"chargingRestoreDefault":@YES};scenes=@[scene(@"a"),scene(@"b")];[SBLockScreenManager sharedInstance].isUILocked=locked;inCallState.connected=connected;inCallState.known=YES;inCallNeeded=YES;UIDevice.currentDevice.batteryState=charging?UIDeviceBatteryStateFull:UIDeviceBatteryStateUnplugged;published=nil;INEvaluate();printf("%s\n",published.UTF8String?:"nil");
 }
 // No application rule: direct call/default/lock fallback equals full scene enumeration.
 for(int enabled=0;enabled<2;enabled++)for(int locked=0;locked<2;locked++)for(int connected=0;connected<2;connected++){
 fixture=@{@"customCPUEnabled":@(enabled),@"homeCPUMode":@"off",@"callMode":@"fullPower",@"lockScreenMode":@"lowPower"};[SBLockScreenManager sharedInstance].isUILocked=locked;inCallState.connected=connected;inCallState.known=YES;inCallNeeded=YES;UIDevice.currentDevice.batteryState=UIDeviceBatteryStateUnplugged;scenes=@[scene(@"a")];published=nil;INEvaluate();printf("%s\n",published.UTF8String?:"nil");
 }
 // Incomplete collection fails safe; exit/home and re-entry preserve priorities.
 fixture=@{@"customCPUEnabled":@YES,@"homeCPUMode":@"off",@"customCPUModes":@{@"a":@"fullPower"},@"callMode":@"lowPower"};[SBLockScreenManager sharedInstance].isUILocked=NO;inCallState.connected=YES;inCallState.known=YES;
 for(NSArray *list in @[@[scene(@"a")],@[],@[scene(@"b")],@[scene(@"a"),scene(@"b")],@[[NSObject new]]]){scenes=list;published=nil;INEvaluate();printf("%s\n",published.UTF8String?:"nil");}
 assert(lpm==229);
}}
'''
def parts(obs,prefs):
 policy=prefs[prefs.index('static NSString * const INCustomCPUEnabledKey'):prefs.index('static const char * const INCustomCPUNotification')]+prefs[prefs.index('static inline BOOL INCustomCPUValidMode'):prefs.index('// Caller serializes UI writes')]
 funcs=obs[obs.index('static const char *INType'):obs.index('#import "ManualCC.h"')]
 evaluate=obs[obs.index('static int INRank'):obs.index('static void INQueueEvaluation(void) {')]
 return head+policy+funcs+evaluate+body
before=parts((R/'tests/a35_Observer.fixture').read_text(),(R/'tests/a35_CustomCPUPreferences.fixture').read_text())
after=parts((R/'addon/Observer.mm').read_text(),(R/'addon/CustomCPUPreferences.h').read_text())
with tempfile.TemporaryDirectory() as d:
 outputs=[]
 for name,text in [('a35',before),('a36',after)]:
  p=Path(d)/(name+'.mm');p.write_text(text)
  subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',d+'/'+name],check=True)
  outputs.append(subprocess.check_output([d+'/'+name],text=True))
 assert outputs[0]==outputs[1],(outputs[0],outputs[1])
 print('PASS a35/a36 exact INEvaluate + rule/rank/scene production bodies: 229 identical outputs across default/split high-priority/call/lock/Full/disabled/no-app-rule/home-exit/reentry/incomplete scenarios; LPM finally always retained; OS transports mocked, not device test')
