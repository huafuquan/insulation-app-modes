#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CustomCPUPreferences.h"
static BOOL color,replaying;
static NSMapTable *batteryInputs;
static void (*batteryOrig)(id,SEL,BOOL);
static BOOL ABI(Method m,const char *ret,const char *arg) {
 if(!m || method_getNumberOfArguments(m)!=(arg?3:2))return NO;
 char *r=method_copyReturnType(m); BOOL ok=r&&!strcmp(r,ret);free(r);
 if(arg){char *a=method_copyArgumentType(m,2);ok=ok&&a&&(!strcmp(a,arg)||(!strcmp(arg,"B")&&!strcmp(a,"c")));free(a);}return ok;
}
static void replace(Class c,SEL s,IMP imp,IMP *old) {
 Method m=class_getInstanceMethod(c,s);*old=method_getImplementation(m);
 class_replaceMethod(c,s,imp,method_getTypeEncoding(m));
}
static void battery(id self,SEL cmd,BOOL input) {
 // Keep the real local input for OFF replay. Never falsify NSProcessInfo LPM.
 if(!replaying)[batteryInputs setObject:@(input) forKey:self];
 BOOL suppress=NO;
 Method charging=class_getInstanceMethod(object_getClass(self),sel_registerName("chargingState"));
 if(color && ABI(charging,"q",NULL))suppress=((NSInteger(*)(id,SEL))objc_msgSend)(self,sel_registerName("chargingState"))==0;
 batteryOrig(self,cmd,suppress?NO:input);
 Method fill=class_getInstanceMethod(object_getClass(self),sel_registerName("_updateFillColor"));
 if(ABI(fill,"v",NULL))((void(*)(id,SEL))objc_msgSend)(self,sel_registerName("_updateFillColor"));
}

static void reload(void) {
 color=[INCustomCPURead()[@"lpmColor"] boolValue];
 replaying=YES;
 for(id v in batteryInputs.keyEnumerator.allObjects)battery(v,sel_registerName("setSaverModeActive:"),[[batteryInputs objectForKey:v] boolValue]);
 replaying=NO;
}
static void install(void) {
 if(batteryOrig)return;
 Class c=NSClassFromString(@"_UIBatteryView");SEL sel=sel_registerName("setSaverModeActive:");
 if(ABI(class_getInstanceMethod(c,sel),"v","B"))replace(c,sel,(IMP)battery,(IMP *)&batteryOrig);
}
void INLPMVisualStart(void) {
 if(![NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"])return;
 static dispatch_once_t once;dispatch_once(&once,^{
 dispatch_async(dispatch_get_main_queue(),^{
 batteryInputs=[NSMapTable weakToStrongObjectsMapTable];reload();install();int token;
 notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){reload();});
 [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){install();}];
 });
 });
}
