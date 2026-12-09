from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
s=(R/'addon/LPMVisual.m').read_text();code=s[s.index('static BOOL color'):s.index('static void reload')]
head=r'''#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <assert.h>
#include <string.h>
@interface Battery:NSObject
@property NSInteger chargingState;
@property BOOL saver;
@property int updates;
-(void)_updateFillColor;
@end
@implementation Battery
-(void)_updateFillColor{self.updates++;}
@end
static void orig(id v,SEL s,BOOL input){((Battery*)v).saver=input;}
'''
body=r'''int main(){@autoreleasepool{
 batteryInputs=[NSMapTable weakToStrongObjectsMapTable];batteryOrig=orig;
 Battery *portrait=[Battery new],*landscape=[Battery new];
 for(Battery *v in @[portrait,landscape])for(int state=0;state<3;state++)for(int enabled=0;enabled<2;enabled++)for(int lpm=0;lpm<2;lpm++){
  v.chargingState=state;color=enabled;battery(v,@selector(setSaverModeActive:),lpm);
  assert(v.saver==(enabled?NO:lpm));assert(v.chargingState==state);assert([[batteryInputs objectForKey:v] boolValue]==lpm);
 }
 color=YES;portrait.chargingState=1;battery(portrait,@selector(setSaverModeActive:),YES);assert(!portrait.saver);
 portrait.chargingState=0;battery(portrait,@selector(setSaverModeActive:),YES);assert(!portrait.saver);
 color=NO;replaying=YES;for(Battery *v in batteryInputs.keyEnumerator.allObjects)battery(v,@selector(setSaverModeActive:),[[batteryInputs objectForKey:v] boolValue]);replaying=NO;
 assert(portrait.saver&&landscape.saver);assert(portrait.updates>0&&landscape.updates>0);
 puts("PASS exact a39 battery() all charging/LPM/switch combinations; two existing view instances, charging transitions and OFF replay preserve real inputs; rendering/OS layout unverified");}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'test.mm';p.write_text(head+code+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
