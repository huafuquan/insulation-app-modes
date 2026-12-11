from pathlib import Path
import tempfile,subprocess
R=Path(__file__).resolve().parents[1]
s=(R/'addon/WiFiCellular.m').read_text();hooks=s[s.index('// Candidate selectors'):s.index('static void INWiFiReload')]
head=r'''#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#include <assert.h>
#include <string.h>
#include "WiFiState.h"
static INWiFiState inWiFiState;static uint64_t inWiFiSession;
static int events,originals;static NSMutableArray *tasks;
static void INWiFiEvent(){events++;INWiFiStateEvent(&inWiFiState);}
static void enqueue(dispatch_queue_t q,dispatch_block_t b){[tasks addObject:[b copy]];}
#define dispatch_async enqueue
static void drain(){NSArray *a=[tasks copy];[tasks removeAllObjects];for(dispatch_block_t b in a)b();}
@interface WiFiBase:NSObject
-(void)_linkDidChange;-(void)_powerStateDidChange;-(int)wrong;
@end
@implementation WiFiBase
-(void)_linkDidChange{originals++;}
-(void)_powerStateDidChange{originals++;}
-(int)wrong{return 1;}
@end
@interface SBWiFiManager:WiFiBase @end
@implementation SBWiFiManager @end
'''
body=r'''int main(){@autoreleasepool{tasks=[NSMutableArray new];
 void (*bad)(id,SEL)=NULL;
 assert(!INWiFiHook(SBWiFiManager.class,"wrong",(IMP)INWiFiLink,&bad));
 assert(!INWiFiHook(SBWiFiManager.class,"absent",(IMP)INWiFiLink,&bad));
 IMP base=class_getMethodImplementation(WiFiBase.class,@selector(_linkDidChange));
 INWiFiInstallHooks();assert(inWiFiLinkOriginal && inWiFiPowerOriginal);IMP installed=class_getMethodImplementation(SBWiFiManager.class,@selector(_linkDidChange));
 INWiFiInstallHooks();assert(installed==class_getMethodImplementation(SBWiFiManager.class,@selector(_linkDidChange)));
 assert(base==class_getMethodImplementation(WiFiBase.class,@selector(_linkDidChange)));
 SBWiFiManager *m=[SBWiFiManager new];INWiFiStateEnable(&inWiFiState,true);
 // No UIApplication active event exists in this test: direct cache callbacks while locked.
 [m _linkDidChange];assert(originals==1&&events==0);drain();assert(events==1);
 uint64_t a=inWiFiState.generation;assert(INWiFiStateSettle(&inWiFiState,a,0,0)==INWiFiWrite);
 assert(INWiFiStateReadback(&inWiFiState,a,0,1)==INWiFiVerified);
 [m _linkDidChange];[m _powerStateDidChange];drain();assert(events==3);
 assert(!INWiFiStateValid(&inWiFiState,a));a=inWiFiState.generation;
 assert(INWiFiStateSettle(&inWiFiState,a,1,1)==INWiFiWrite);assert(INWiFiStateReadback(&inWiFiState,a,1,0)==INWiFiVerified);
 [m _linkDidChange];inWiFiSession++;INWiFiStateEnable(&inWiFiState,false);drain();assert(events==3);
 [m _powerStateDidChange];drain();assert(events==3); // OFF original preserved, no work
 INWiFiStateEnable(&inWiFiState,true);[m _powerStateDidChange];drain();assert(events==4);
 [[WiFiBase new] _linkDidChange];assert(events==4); // inherited original unaffected, no recursion
 puts("PASS exact a39 hook ABI/install/session + production state machine: lock loss/restore/power bursts, disabled/old callbacks; OS callback delivery mocked, not device proof");}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'test.mm';p.write_text(head+hooks+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-I'+str(R/'addon'),'-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
