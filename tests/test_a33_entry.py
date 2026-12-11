from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
s=(R/'addon/Entry.m').read_text().replace('__attribute__((constructor)) ','')
head=r'''#import <Foundation/Foundation.h>
#include <assert.h>
static const char *prog;static NSString *bundle;static int ui,observer,visual,refresh,autolock;
static const char *fakeprog(void){return prog;}
@interface TestBundle:NSObject
+(TestBundle *)mainBundle;
-(NSString *)bundleIdentifier;
@end
@implementation TestBundle
+(TestBundle *)mainBundle{return [self new];}
-(NSString *)bundleIdentifier{return bundle;}
@end
#define NSBundle TestBundle
#define getprogname fakeprog
void INCustomCPUUIStart(void){ui++;}
void INObserverStart(void){observer++;}
void INLPMVisualStart(void){visual++;}
void INLPMRefreshStart(void){refresh++;}
void INLPMAutoLockStart(NSString *role){assert([role isEqual:@"SpringBoard"]||[role isEqual:@"profiled"]||[role isEqual:@"Preferences"]);autolock++;}
'''
end=r'''int main(){@autoreleasepool{
prog="profiled";bundle=@"com.apple.Preferences";INHelperStart();assert(autolock==1&&!ui&&!observer&&!visual&&!refresh);
prog="backboardd";INHelperStart();assert(refresh==1&&autolock==1&&!ui);
prog="SpringBoard";bundle=@"com.apple.springboard";INHelperStart();assert(observer==1&&visual==1&&autolock==2&&!ui);
prog="Preferences";bundle=@"com.apple.Preferences";INHelperStart();assert(ui==1&&autolock==3);
prog="other";bundle=@"other";INHelperStart();assert(ui==1&&autolock==3&&refresh==1);
puts("PASS exact Entry.m strict profiled/backboardd early-return, SpringBoard, Preferences, unknown process routing");}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.m';p.write_text(head+s+end)
 subprocess.run(['xcrun','clang','-fobjc-arc','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
