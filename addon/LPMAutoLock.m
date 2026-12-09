#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>
#import <dlfcn.h>
#include <stdatomic.h>
#include <string.h>
#include <stdlib.h>
// No UIKit, no preference migration, no directory locks, no persistent writes.
static _Atomic(bool) INALActive;
static BOOL (*INALIdleOriginal)(id,SEL,id);
static id (*INALRestrictionsOriginal)(id,SEL);
static void (*INALSettingsOriginal)(id,SEL);
static BOOL INALStarted;
static NSString *INALRole;
static NSString *INALMappedPath(NSString *mapped, NSString *image) {
 if(mapped.length)return mapped;
 if(image.length){
  NSString *link=[[image stringByDeletingLastPathComponent] stringByAppendingPathComponent:@".jbroot"];
  NSString *root=[link stringByResolvingSymlinksInPath];
  if(![root isEqualToString:link])return [root stringByAppendingPathComponent:@"var/mobile/Library/Preferences/hua.insulationhelper.plist"];
 }
 return nil; // Never silently read a different, unmapped preference domain.
}
static NSString *INALConfigPath(void) {
 NSString *raw=@"/var/mobile/Library/Preferences/hua.insulationhelper.plist";
 NSString *(*map)(NSString *)=(void *)dlsym(RTLD_DEFAULT,"_Z6jbrootP8NSString");
 NSString *mapped=map?map(raw):nil;
 Dl_info image={0};dladdr((const void *)&INALConfigPath,&image);
 return INALMappedPath(mapped,image.dli_fname?[NSString stringWithUTF8String:image.dli_fname]:nil);
}
static BOOL INALReadEnabled(NSString *path) {
 if(!path.length)return NO;
 NSData *data=[NSData dataWithContentsOfFile:path];
 id p=data?[NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL]:nil;
 id value=[p isKindOfClass:NSDictionary.class]?p[@"lpmAutoLock"]:nil;
 return [value isKindOfClass:NSNumber.class] && [value boolValue];
}
static void INALReload(void){atomic_store(&INALActive,INALReadEnabled(INALConfigPath()));}
// iPhone15,3 / iOS16.2 runtime evidence: B24@0:8@16, NOT void(BOOL).
static BOOL INALIdle(id self,SEL cmd,id batterySaverMode) {
 if(atomic_load(&INALActive))return NO;
 return INALIdleOriginal(self,cmd,batterySaverMode);
}
static id INALRestrictions(id self,SEL cmd) {
 return atomic_load(&INALActive)?nil:INALRestrictionsOriginal(self,cmd);
}
static BOOL INALABI(Method m,const char *ret,const char *arg) {
 if(!m||method_getNumberOfArguments(m)!=(arg?3:2))return NO;
 char *r=method_copyReturnType(m);BOOL good=r&&!strcmp(r,ret);free(r);
 if(arg){char *a=method_copyArgumentType(m,2);good=good&&a&&!strcmp(a,arg);free(a);}return good;
}
static void INALSettings(id self,SEL cmd) {
 INALSettingsOriginal(self,cmd);
 if(!atomic_load(&INALActive))return;
 SEL get=sel_registerName("specifierForID:");
 if(!INALABI(class_getInstanceMethod(object_getClass(self),get),"@","@"))return;
 id spec=((id(*)(id,SEL,id))objc_msgSend)(self,get,@"AUTOLOCK");
 SEL set=sel_registerName("setProperty:forKey:");
 Method m=class_getInstanceMethod(object_getClass(spec),set);
 if(!m||method_getNumberOfArguments(m)!=4)return;
 NSMethodSignature *sig=[spec methodSignatureForSelector:set];
 if(strcmp(sig.methodReturnType,"v")||strcmp([sig getArgumentTypeAtIndex:2],"@")||strcmp([sig getArgumentTypeAtIndex:3],"@"))return;
 ((void(*)(id,SEL,id,id))objc_msgSend)(spec,set,@YES,@"enabled");
}
static void INALReplace(Class c,SEL s,IMP replacement,IMP *original) {
 Method m=class_getInstanceMethod(c,s);*original=method_getImplementation(m);
 class_replaceMethod(c,s,replacement,method_getTypeEncoding(m));
}
static void INALInstall(void) {
 if([INALRole isEqualToString:@"SpringBoard"]&&!INALIdleOriginal){
  Class c=NSClassFromString(@"SBIdleTimerDescriptorFactory");SEL s=sel_registerName("updateIdleTimerSettingsForBatterySaverMode:");
  if(INALABI(class_getInstanceMethod(c,s),"B","@"))INALReplace(c,s,(IMP)INALIdle,(IMP *)&INALIdleOriginal);
 }
 if([INALRole isEqualToString:@"profiled"]&&!INALRestrictionsOriginal){
  Class c=NSClassFromString(@"MCBatterySaverMode");SEL s=sel_registerName("currentBatterySaverRestrictions");
  if(INALABI(class_getClassMethod(c,s),"@",NULL))INALReplace(object_getClass(c),s,(IMP)INALRestrictions,(IMP *)&INALRestrictionsOriginal);
 }
 if([INALRole isEqualToString:@"Preferences"]&&!INALSettingsOriginal){
  SEL s=sel_registerName("updateAutoLockSpecifier");
  Class c=NSClassFromString(@"DBSSettingsController");
  if(!INALABI(class_getInstanceMethod(c,s),"v",NULL))c=NSClassFromString(@"PSUIDisplayController");
  if(INALABI(class_getInstanceMethod(c,s),"v",NULL))INALReplace(c,s,(IMP)INALSettings,(IMP *)&INALSettingsOriginal);
 }
}
#import <mach-o/dyld.h>
static int INALPending, INALInstalled;
static BOOL INALComplete(void) {
 return ([INALRole isEqualToString:@"SpringBoard"] && INALIdleOriginal) ||
 ([INALRole isEqualToString:@"profiled"] && INALRestrictionsOriginal) ||
 ([INALRole isEqualToString:@"Preferences"] && INALSettingsOriginal);
}
static void INALQueueInstall(void) {
 if(__atomic_load_n(&INALInstalled,__ATOMIC_ACQUIRE))return;
 if(__atomic_exchange_n(&INALPending,1,__ATOMIC_ACQ_REL))return;
 dispatch_async(dispatch_get_main_queue(),^{
  if(!INALComplete())INALInstall();
  if(INALComplete())__atomic_store_n(&INALInstalled,1,__ATOMIC_RELEASE);
  __atomic_store_n(&INALPending,0,__ATOMIC_RELEASE);
 });
}
static void INALImageAdded(const struct mach_header *header,intptr_t slide) {
 (void)header;(void)slide;
 INALQueueInstall();
}
void INLPMAutoLockStart(NSString *role) {
 if(INALStarted||![@[@"SpringBoard",@"Preferences",@"profiled"] containsObject:role])return;
 INALStarted=YES;INALRole=[role copy];INALReload();INALInstall();
 int token;
 notify_register_dispatch("com.doimty.insulation.customcpu.changed",&token,dispatch_get_main_queue(),^(__unused int t){INALReload();INALInstall();});
 [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){INALQueueInstall();}];
 _dyld_register_func_for_add_image(INALImageAdded);
}
