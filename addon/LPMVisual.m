#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import "CustomCPUPreferences.h"
// Narrow loader: SpringBoard and Preferences only. No profiled / MDM hooks.
static BOOL autoLock, color;
static NSMapTable *batteryInputs;
static NSHashTable *idleFactories;
static NSMapTable *idleInputs;
static BOOL replaying;
static void (*batteryOrig)(id,SEL,BOOL);
static void (*idleOrig)(id,SEL,BOOL);
static void (*settingsOrig)(id,SEL);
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
static void idle(id self,SEL cmd,BOOL input) {
 [idleFactories addObject:self];[idleInputs setObject:@(input) forKey:self];
 // Unlike the broad reference's nil restrictions, only the saver argument to
 // this idle timer factory is neutralized. Other restrictions still run in orig.
 idleOrig(self,cmd,autoLock?NO:input);
}
static void settings(id self,SEL cmd) {
 settingsOrig(self,cmd); if(!autoLock)return;
 SEL get=sel_registerName("specifierForID:");
 Method m=class_getInstanceMethod(object_getClass(self),get);
 if(!ABI(m,"@","@"))return;
 id spec=((id(*)(id,SEL,id))objc_msgSend)(self,get,@"AUTOLOCK");
 Method set=class_getInstanceMethod(object_getClass(spec),sel_registerName("setProperty:forKey:"));
 if(!set || method_getNumberOfArguments(set)!=4)return;
 NSMethodSignature *sig=[spec methodSignatureForSelector:sel_registerName("setProperty:forKey:")];
 if(strcmp(sig.methodReturnType,"v")||strcmp([sig getArgumentTypeAtIndex:2],"@")||strcmp([sig getArgumentTypeAtIndex:3],"@"))return;
 ((void(*)(id,SEL,id,id))objc_msgSend)(spec,sel_registerName("setProperty:forKey:"),@YES,@"enabled");
}
static NSString *configPath(void) {
 Dl_info image={0};
 if(dladdr((const void *)&configPath,&image)&&image.dli_fname){
  NSString *base=[[NSString stringWithUTF8String:image.dli_fname] stringByDeletingLastPathComponent];
  NSString *root=[[base stringByAppendingPathComponent:@".jbroot"] stringByResolvingSymlinksInPath];
  NSString *p=[root stringByAppendingPathComponent:@"var/mobile/Library/Preferences/com.doimty.insulation-customcpu.plist"];
  if([NSFileManager.defaultManager fileExistsAtPath:p])return p;
 }
 return INCustomCPUPlistPath();
}
static void reload(void) {
 NSDictionary *p=[NSDictionary dictionaryWithContentsOfFile:configPath()];
 BOOL old=autoLock; autoLock=[p[@"lpmAutoLock"] boolValue];color=[p[@"lpmColor"] boolValue];
 replaying=YES;
 for(id v in batteryInputs.keyEnumerator.allObjects)battery(v,sel_registerName("setSaverModeActive:"),[[batteryInputs objectForKey:v] boolValue]);
 replaying=NO;
 if(old!=autoLock)for(id v in idleFactories.allObjects)idleOrig(v,sel_registerName("updateIdleTimerSettingsForBatterySaverMode:"),autoLock?NO:[[idleInputs objectForKey:v] boolValue]);
}
static void install(void) {
 BOOL sb=[NSBundle.mainBundle.bundleIdentifier isEqual:@"com.apple.springboard"];
 if(sb && !batteryOrig){Class c=NSClassFromString(@"_UIBatteryView");SEL s=sel_registerName("setSaverModeActive:");if(ABI(class_getInstanceMethod(c,s),"v","B"))replace(c,s,(IMP)battery,(IMP *)&batteryOrig);}
 if(sb && !idleOrig){Class c=NSClassFromString(@"SBIdleTimerDescriptorFactory");SEL s=sel_registerName("updateIdleTimerSettingsForBatterySaverMode:");if(ABI(class_getInstanceMethod(c,s),"v","B"))replace(c,s,(IMP)idle,(IMP *)&idleOrig);}
 if(!sb && !settingsOrig){Class c=NSClassFromString(@"DBSSettingsController")?:NSClassFromString(@"PSUIDisplayController");SEL s=sel_registerName("updateAutoLockSpecifier");if(ABI(class_getInstanceMethod(c,s),"v",NULL))replace(c,s,(IMP)settings,(IMP *)&settingsOrig);}
}
__attribute__((constructor)) static void start(void) {
 NSString *b=NSBundle.mainBundle.bundleIdentifier;
 if(![b isEqual:@"com.apple.springboard"]&&![b isEqual:@"com.apple.Preferences"])return;
 dispatch_async(dispatch_get_main_queue(),^{
  batteryInputs=[NSMapTable weakToStrongObjectsMapTable];idleFactories=[NSHashTable weakObjectsHashTable];idleInputs=[NSMapTable weakToStrongObjectsMapTable];
  reload();install();int token;
  notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){reload();});
  [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){install();}];
 });
}
