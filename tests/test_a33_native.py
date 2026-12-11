from pathlib import Path
import subprocess,tempfile,sys
R=Path(__file__).resolve().parents[1]
src=(R/'addon/LPMAutoLock.m').read_text()
head=r'''
#include <assert.h>
@interface SBIdleTimerDescriptorFactory:NSObject
-(BOOL)updateIdleTimerSettingsForBatterySaverMode:(id)x;
@end
static int calls;static id seen;static BOOL result;
@implementation SBIdleTimerDescriptorFactory
-(BOOL)updateIdleTimerSettingsForBatterySaverMode:(id)x{calls++;seen=x;return result;}
@end
@interface MCBatterySaverMode:NSObject
+(id)currentBatterySaverRestrictions;
@end
static id restrictions;
@implementation MCBatterySaverMode
+(id)currentBatterySaverRestrictions{return restrictions;}
@end
@interface TestSpec:NSObject
@property id enabled;
-(void)setProperty:(id)p forKey:(id)k;
@end
@implementation TestSpec
-(void)setProperty:(id)p forKey:(id)k{assert([k isEqual:@"enabled"]);self.enabled=p;}
@end
@interface PSUIDisplayController:NSObject
@property TestSpec *spec;
-(void)updateAutoLockSpecifier;
-(id)specifierForID:(id)key;
@end
@implementation PSUIDisplayController
-(void)updateAutoLockSpecifier{calls++;self.spec.enabled=@NO;}
-(id)specifierForID:(id)key{assert([key isEqual:@"AUTOLOCK"]);return self.spec;}
@end
'''
end=r'''
int main(){@autoreleasepool{
SBIdleTimerDescriptorFactory *factory=[SBIdleTimerDescriptorFactory new];id token=[NSObject new];
assert(INALABI(class_getInstanceMethod(factory.class,@selector(updateIdleTimerSettingsForBatterySaverMode:)),"B","@"));
assert(!INALABI(class_getInstanceMethod(factory.class,@selector(updateIdleTimerSettingsForBatterySaverMode:)),"v","B"));
INALRole=@"SpringBoard";INALInstall();assert(INALIdleOriginal);calls=0;
for(int i=0;i<2;i++){result=i;atomic_store(&INALActive,false);assert([factory updateIdleTimerSettingsForBatterySaverMode:token]==result);assert(seen==token);}
assert(calls==2);atomic_store(&INALActive,true);assert(![factory updateIdleTimerSettingsForBatterySaverMode:token]&&calls==2);
atomic_store(&INALActive,false);result=YES;assert([factory updateIdleTimerSettingsForBatterySaverMode:nil]&&seen==nil&&calls==3);
INALRole=@"profiled";INALInstall();assert(INALRestrictionsOriginal);restrictions=@{@"notMDM":@YES};assert([MCBatterySaverMode currentBatterySaverRestrictions]==restrictions);atomic_store(&INALActive,true);assert(![MCBatterySaverMode currentBatterySaverRestrictions]);atomic_store(&INALActive,false);assert([MCBatterySaverMode currentBatterySaverRestrictions]==restrictions);
INALRole=@"Preferences";INALInstall();assert(INALSettingsOriginal);PSUIDisplayController *vc=[PSUIDisplayController new];vc.spec=[TestSpec new];[vc updateAutoLockSpecifier];assert(![vc.spec.enabled boolValue]);atomic_store(&INALActive,true);[vc updateAutoLockSpecifier];assert([vc.spec.enabled boolValue]);atomic_store(&INALActive,false);[vc updateAutoLockSpecifier];assert(![vc.spec.enabled boolValue]);
NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];NSFileManager *fm=NSFileManager.defaultManager;assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]);NSString *p=[dir stringByAppendingPathComponent:@"hua.insulationhelper.plist"];
assert(!INALReadEnabled(nil)&&!INALReadEnabled(p));assert([@{@"other":@7} writeToFile:p atomically:YES]);assert(!INALReadEnabled(p));assert(([@{@"lpmAutoLock":@YES,@"userTime":@120} writeToFile:p atomically:YES]));NSData *before=[NSData dataWithContentsOfFile:p];assert(INALReadEnabled(p));assert([before isEqual:[NSData dataWithContentsOfFile:p]]);assert([@{@"lpmAutoLock":@"YES"} writeToFile:p atomically:YES]);assert(!INALReadEnabled(p));assert([@"bad" writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:NULL]);assert(!INALReadEnabled(p));
NSString *image=[dir stringByAppendingPathComponent:@"Inject/InsulationHelper.dylib"];assert([fm createDirectoryAtPath:[image stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:NULL]);assert([fm createSymbolicLinkAtPath:[[image stringByDeletingLastPathComponent] stringByAppendingPathComponent:@".jbroot"] withDestinationPath:dir error:NULL]);assert([INALMappedPath(nil,image) isEqual:[dir stringByAppendingPathComponent:@"var/mobile/Library/Preferences/hua.insulationhelper.plist"]]);assert([INALMappedPath(@"/mapped",image) isEqual:@"/mapped"]);assert(!INALMappedPath(nil,@"/nonexistent/Inject.dylib"));[fm removeItemAtPath:dir error:NULL];
puts("PASS a33 exact production: BOOL(id) hook install, original object/return/nil forwarding; active NO without orig; metaclass nil/OFF restore; Preferences fallback+orig-before-enable; real disk absent/malformed/wrong type/read-only; deterministic mapped/symlink path");
}}
'''
assert 'INStoreRead' not in src and 'flock' not in src and 'writeToFile' not in src
assert '__attribute__((constructor))' not in src
if sys.platform!='darwin':raise SystemExit('Mac required')
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'test.m';p.write_text(src+head+end)
 subprocess.run(['xcrun','clang','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
