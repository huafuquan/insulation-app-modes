"""macOS executes unchanged production bodies. Only paths and OS transport injected.
Does not model/reimplement preference transaction or claim hardware application.
"""
from pathlib import Path
import subprocess,tempfile,sys
R=Path(__file__).resolve().parents[1]
H=R/'companion-test-source'
# Paired source supplied outside production payload by build operator.
if not H.exists(): H=Path('/var/minis/shared/ScreenCoreHelper/drawer78/source')
u=(R/'addon/UI.m').read_text();g=(R/'addon/GlobalPolicy.h').read_text()
assert 'class_replaceMethod(root,NSSelectorFromString(@"insCurrentMode")' not in u
assert '[NSHashTable weakObjectsHashTable]' in u and 'root.isViewLoaded && root.view.window' in u
assert 'com.doimty.insulation.runtimeState' not in g and 'restartThermalMonitor' not in g
assert 'Version: 0.1.43.5+appmode30.1' in (R/'tools/package.py').read_text()
if sys.platform!='darwin':print('PASS static a30; Foundation execution requires Mac');sys.exit()
# Real ManualIntent header, real IN76Write, real INWriteGlobal; filesystem actual.
w=(H/'SCHInsulation76.inc').read_text().split('static NSString *IN76Write',1)[1]
w='static NSString *IN76Write'+w
globalwrite='static BOOL INWriteGlobal'+g.split('static BOOL INWriteGlobal',1)[1].split('static void INSubmit',1)[0]
head=r'''#import <Foundation/Foundation.h>
#import "ManualIntent.h"
#include <assert.h>
static NSString *dir;static BOOL present=YES;static int posts=0;
static NSString *IN76Path(){return [dir stringByAppendingPathComponent:@"native.plist"];}
static BOOL IN76Present(){return present;}
static NSDictionary *IN76Prefs(){return [NSDictionary dictionaryWithContentsOfFile:IN76Path()];}
static NSString *INGlobalPath(){return IN76Path();}
static NSDictionary *INReadDictionary(NSString *p){return [NSDictionary dictionaryWithContentsOfFile:p];}
static BOOL INCustomCPUValidMode(NSString *s){return [@[@"off",@"lowPower",@"fullPower"] containsObject:s?:@""];}
static void Post(CFNotificationCenterRef c,CFStringRef n,const void *o,CFDictionaryRef d,Boolean b){assert([(__bridge NSString*)n isEqual:@"com.doimty.insulation-executePuppetEvent"]);posts++;}
#define CFNotificationCenterPostNotification Post
static void reset(){[[NSFileManager defaultManager] removeItemAtPath:dir error:nil];assert([[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil]);assert(([@{@"thermalPowerMode":@"off",@"cpu":@YES,@"gpu":@NO,@"display":@YES,@"other":@NO,@"unknown":@{@"future":@7}} writeToFile:IN76Path() atomically:YES]));posts=0;present=YES;}
'''
end=r'''
int main(){@autoreleasepool{
dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];reset();
assert(!IN76Write(@"fullPower")&&posts==1);assert([INManualRead(dir)[@"mode"] isEqual:@"fullPower"]);
assert([IN76Prefs()[@"unknown"] isEqual:@{@"future":@7}]);assert([IN76Prefs()[@"cpu"] boolValue]);assert(![IN76Prefs()[@"gpu"] boolValue]);
posts=0;assert(!IN76Write(@"fullPower")&&posts==0); // original native same value: no execute
NSMutableDictionary *m=[IN76Prefs() mutableCopy];m[@"thermalOverridesSuspended"]=@YES;m[@"new-field"]=@42;[m writeToFile:IN76Path() atomically:YES];assert(!IN76Write(@"fullPower")&&posts==1);assert(!IN76Prefs()[@"thermalOverridesSuspended"]);assert([IN76Prefs()[@"new-field"] isEqual:@42]);
reset();present=NO;assert(IN76Write(@"lowPower")&&posts==0&&!INManualRead(dir));present=YES;assert(IN76Write(@"off")&&posts==0);
reset();[[NSFileManager defaultManager] removeItemAtPath:IN76Path() error:nil];assert(IN76Write(@"fullPower")&&posts==0&&!INManualRead(dir));
reset();[[NSFileManager defaultManager] createDirectoryAtPath:[INManualPath(dir) stringByAppendingString:@".lock"] withIntermediateDirectories:NO attributes:nil error:nil];assert(IN76Write(@"lowPower")&&posts==1);assert([IN76Prefs()[@"thermalPowerMode"] isEqual:@"lowPower"]);assert(!INManualRead(dir)); // truthful partial commit
reset();m=[IN76Prefs() mutableCopy];m[@"thermalOverridesSuspended"]=@YES;[m writeToFile:IN76Path() atomically:YES];assert(!INWriteGlobal(@"fullPower")&&posts==0);assert([IN76Prefs()[@"thermalOverridesSuspended"] boolValue]);
reset();assert(INWriteGlobal(@"lowPower")&&posts==1);assert([IN76Prefs()[@"unknown"] isEqual:@{@"future":@7}]);assert(!INWriteGlobal(@"invalid")&&posts==1);
// Explicit deterministic last-writer interleaving. This establishes, not hides,
// the remaining non-atomic native/intent two-file boundary.
reset();assert(!IN76Write(@"fullPower"));assert(INWriteGlobal(@"lowPower"));assert([INManualRead(dir)[@"mode"] isEqual:@"fullPower"]);assert([IN76Prefs()[@"thermalPowerMode"] isEqual:@"lowPower"]);
reset();assert(INWriteGlobal(@"lowPower"));assert(!IN76Write(@"fullPower"));assert([IN76Prefs()[@"thermalPowerMode"] isEqual:@"fullPower"]);
// Manual intent concurrent writers: exact real flock protocol protects plist.
dispatch_group_t group=dispatch_group_create();for(int i=0;i<20;i++)dispatch_group_async(group,dispatch_get_global_queue(0,0),^{@autoreleasepool{assert(INManualWrite(dir,@"off",@"test"));}});dispatch_group_wait(group,DISPATCH_TIME_FOREVER);assert([INManualRead(dir)[@"mode"] isEqual:@"off"]);
[[NSFileManager defaultManager] removeItemAtPath:dir error:nil];puts("PASS a30 exact IN76Write/INWriteGlobal/ManualIntent: same-value, suspended resume, failure/partial commit, unknown fields, four switches, notification counts, real flock concurrent intent; last-writer boundary reproduced");
}}
'''
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'test.mm';p.write_text(head+w+globalwrite+end)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation','-I'+str(H),str(p),'-o',t+'/run'],check=True)
 subprocess.run([t+'/run'],check=True)
print('PASS static weak lifecycle gate/native getter retained; no UIKit/device lifecycle execution claimed')
