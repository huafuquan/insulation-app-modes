// a38: independent, event-driven mobile-data management. Never changes RAT/radio power.
#import "CustomCPUPreferences.h"
#import <Network/Network.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>
#include "WiFiState.h"
static INWiFiState inWiFiState;
static uint64_t inWiFiSession;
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
static void INWiFiReadback(uint64_t ticket) {
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  if(!INWiFiStateValid(&inWiFiState,ticket))return;
  int action=INWiFiStateReadback(&inWiFiState,ticket,(int)INWiFiSnapshot(),inDataRead?inDataRead():-1);
  if(action==INWiFiVerify)INWiFiReadback(ticket);
  // Verified/failed deliberately remains internal: no unproven success UI.
 });
}
static void INWiFiEvent(void) {
 uint64_t ticket=INWiFiStateEvent(&inWiFiState);if(!ticket)return;
 // Every event invalidates prior tickets. Only the trailing latest event acts;
 // bursts are never discarded while a settling/readback task is outstanding.
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,600*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
  if(!INWiFiStateValid(&inWiFiState,ticket))return;
  int action=INWiFiStateSettle(&inWiFiState,ticket,(int)INWiFiSnapshot(),inDataRead?inDataRead():-1);
  if(action==INWiFiWrite && inDataWrite){
   inDataWrite(inWiFiState.wanted);INWiFiReadback(ticket);
  }
 });
}
// Candidate selectors evidenced in real runtime headers; target availability and
// complete no-argument void ABI are checked at runtime. Never infer a notification.
static void (*inWiFiLinkOriginal)(id,SEL), (*inWiFiPowerOriginal)(id,SEL);
static BOOL inWiFiHooksInstalled;
static void INWiFiDeliver(void) {
 // Always enqueue after original cache update; capture session before queueing.
 uint64_t session=__atomic_load_n(&inWiFiSession,__ATOMIC_ACQUIRE);
 dispatch_async(dispatch_get_main_queue(),^{if(session==inWiFiSession && inWiFiState.enabled)INWiFiEvent();});
}
static void INWiFiLink(id self,SEL cmd){inWiFiLinkOriginal(self,cmd);INWiFiDeliver();}
static void INWiFiPower(id self,SEL cmd){inWiFiPowerOriginal(self,cmd);INWiFiDeliver();}
static BOOL INWiFiHook(Class c,const char *name,IMP replacement,void (**original)(id,SEL)) {
 SEL sel=sel_registerName(name);Method m=class_getInstanceMethod(c,sel);
 if(!m || method_getNumberOfArguments(m)!=2)return NO;
 char *r=method_copyReturnType(m),*a=method_copyArgumentType(m,0),*b=method_copyArgumentType(m,1);
 BOOL valid=r && !strcmp(r,"v") && a && !strcmp(a,"@") && b && !strcmp(b,":");free(r);free(a);free(b);
 if(!valid)return NO;
 IMP old=method_getImplementation(m);if(!old || old==replacement)return NO;
 *original=(void(*)(id,SEL))old;
 // class_replaceMethod creates an own slot if inherited; never mutate superclass.
 class_replaceMethod(c,sel,replacement,method_getTypeEncoding(m));return YES;
}
static void INWiFiInstallHooks(void) {
 if(inWiFiHooksInstalled)return;
 Class c=NSClassFromString(@"SBWiFiManager");if(!c)return;
 if(!inWiFiLinkOriginal)INWiFiHook(c,"_linkDidChange",(IMP)INWiFiLink,&inWiFiLinkOriginal);
 if(!inWiFiPowerOriginal)INWiFiHook(c,"_powerStateDidChange",(IMP)INWiFiPower,&inWiFiPowerOriginal);
 inWiFiHooksInstalled=inWiFiLinkOriginal && inWiFiPowerOriginal;
}
static void INWiFiReload(void) {
 INWiFiInstallHooks();
 BOOL desired=[INCustomCPURead()[@"wifiAutoCellular"] boolValue];
 if(desired==inWiFiState.enabled){if(desired)INWiFiEvent();return;}
 INWiFiStateEnable(&inWiFiState,desired);__atomic_add_fetch(&inWiFiSession,1,__ATOMIC_ACQ_REL);
 if(!desired){
  if(inWiFiMonitor){nw_path_monitor_cancel(inWiFiMonitor);inWiFiMonitor=nil;}
  if(inWiFiActive){[NSNotificationCenter.defaultCenter removeObserver:inWiFiActive];inWiFiActive=nil;}
  return; // leave the mobile-data switch exactly as it is
 }
 if(!inDataRead){
  void *h=dlopen("/System/Library/Frameworks/CoreTelephony.framework/CoreTelephony",RTLD_LAZY);
  if(h){inDataRead=(int(*)(void))dlsym(h,"CTCellularDataPlanGetIsEnabled");inDataWrite=(void(*)(int))dlsym(h,"CTCellularDataPlanSetIsEnabled");}
 }
 uint64_t session=__atomic_load_n(&inWiFiSession,__ATOMIC_ACQUIRE);
 inWiFiMonitor=nw_path_monitor_create_with_type(nw_interface_type_wifi);
 nw_path_monitor_set_queue(inWiFiMonitor,dispatch_get_main_queue());
 nw_path_monitor_set_update_handler(inWiFiMonitor,^(__unused nw_path_t path){if(session==inWiFiSession)INWiFiEvent();});
 nw_path_monitor_start(inWiFiMonitor);
 inWiFiActive=[NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){if(session==inWiFiSession)INWiFiEvent();}];
 INWiFiEvent();
}
void INWiFiCellularStart(void) {
 dispatch_async(dispatch_get_main_queue(),^{
  static int token;notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){INWiFiReload();});
  INWiFiReload();
 });
}
