// a38: independent, event-driven mobile-data management. Never changes RAT/radio power.
#import "CustomCPUPreferences.h"
#import <Network/Network.h>
#import <objc/message.h>
#include <string.h>
static BOOL inWiFiEnabled, inWiFiPending;
static NSUInteger inWiFiGeneration;
static nw_path_monitor_t inWiFiMonitor;
static id inWiFiActive;
static int (*inDataRead)(void);
static void (*inDataWrite)(int);
// Header evidence: nst/iOS-Runtime-Headers SpringBoard.framework/SBWiFiManager.h.
// bool ABI is checked before invoking private selectors; unavailable => no writes.
static BOOL INWiFiBool(id manager, SEL selector, BOOL *value) {
 NSMethodSignature *s=[manager methodSignatureForSelector:selector];
 if(!s || s.numberOfArguments!=2 || (strcmp(s.methodReturnType,"B") && strcmp(s.methodReturnType,"c")))return NO;
 *value=((BOOL(*)(id,SEL))objc_msgSend)(manager,selector);return YES;
}
static NSInteger INWiFiSnapshot(void) {
 Class c=NSClassFromString(@"SBWiFiManager");
 if(!c || ![c respondsToSelector:@selector(sharedInstance)])return -1;
 id m=((id(*)(id,SEL))objc_msgSend)(c,@selector(sharedInstance));
 BOOL powered=NO,associated=NO;
 if(!m || !INWiFiBool(m,NSSelectorFromString(@"wiFiEnabled"),&powered) || !INWiFiBool(m,NSSelectorFromString(@"isAssociated"),&associated))return -1;
 if(associated && !powered)return -1; // contradictory transition, never infer disconnected
 return associated?1:0;
}
static void INWiFiEvent(void) {
 if(!inWiFiEnabled || inWiFiPending)return;
 NSInteger first=INWiFiSnapshot();
 if(first<0)return;
 inWiFiPending=YES;NSUInteger generation=inWiFiGeneration;
 // A single cancellable-by-generation settling task, not a timer loop/poll.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,600*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  if(generation!=inWiFiGeneration)return;
  inWiFiPending=NO;if(!inWiFiEnabled)return;
  NSInteger now=INWiFiSnapshot();if(now<0 || now!=first)return;
  if(!inDataRead || !inDataWrite)return;
  int current=inDataRead();if(current!=0 && current!=1)return;
  int wanted=now?0:1;
  if(current!=wanted)inDataWrite(wanted);
  // No success UI or cached success: next event always reads real state again.
 });
}
static void INWiFiReload(void) {
 BOOL desired=[INCustomCPURead()[@"wifiAutoCellular"] boolValue];
 if(desired==inWiFiEnabled){if(desired)INWiFiEvent();return;}
 inWiFiEnabled=desired;++inWiFiGeneration;inWiFiPending=NO;
 if(!desired){
  if(inWiFiMonitor){nw_path_monitor_cancel(inWiFiMonitor);inWiFiMonitor=nil;}
  if(inWiFiActive){[NSNotificationCenter.defaultCenter removeObserver:inWiFiActive];inWiFiActive=nil;}
  return; // leave the mobile-data switch exactly as it is
 }
 if(!inDataRead){
  void *h=dlopen("/System/Library/Frameworks/CoreTelephony.framework/CoreTelephony",RTLD_LAZY);
  if(h){inDataRead=(int(*)(void))dlsym(h,"CTCellularDataPlanGetIsEnabled");inDataWrite=(void(*)(int))dlsym(h,"CTCellularDataPlanSetIsEnabled");}
 }
 inWiFiMonitor=nw_path_monitor_create_with_type(nw_interface_type_wifi);
 nw_path_monitor_set_queue(inWiFiMonitor,dispatch_get_main_queue());
 nw_path_monitor_set_update_handler(inWiFiMonitor,^(__unused nw_path_t path){INWiFiEvent();});
 nw_path_monitor_start(inWiFiMonitor);
 inWiFiActive=[NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){INWiFiEvent();}];
 INWiFiEvent();
}
void INWiFiCellularStart(void) {
 dispatch_async(dispatch_get_main_queue(),^{
  static int token;notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){INWiFiReload();});
  INWiFiReload();
 });
}
