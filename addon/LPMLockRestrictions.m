#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <notify.h>
#import <dlfcn.h>
#include <stdatomic.h>
#include <string.h>
static _Atomic(bool) active;
static id (*saved)(id,SEL);
static NSString *config(void) {
 NSString *p=@"/var/mobile/Library/Preferences/com.doimty.insulation-customcpu.plist";
 NSString *(*map)(NSString *)=(void *)dlsym(RTLD_DEFAULT,"_Z6jbrootP8NSString");
 if(map)return map(p);
 Dl_info i={0};
 if(dladdr((void *)&config,&i)&&i.dli_fname){
  NSString *base=[[NSString stringWithUTF8String:i.dli_fname] stringByDeletingLastPathComponent];
  NSString *link=[base stringByAppendingPathComponent:@".jbroot"];
  NSString *root=[link stringByResolvingSymlinksInPath];
  if(![root isEqual:link])return [root stringByAppendingPathComponent:[p substringFromIndex:1]];
 }
 return p;
}
static void loadConfig(void){
 NSError *error=nil; NSData *data=[NSData dataWithContentsOfFile:config() options:0 error:&error];
 id p=data?[NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:&error]:nil;
 atomic_store(&active,[p isKindOfClass:NSDictionary.class]&&[p[@"lpmAutoLock"] boolValue]);
 NSLog(@"[InsulationLock] config=%@ readable=%d enabled=%d error=%@",config(),data!=nil,atomic_load(&active),error);
}
static id replacement(id self,SEL cmd){return atomic_load(&active)?nil:saved(self,cmd);}
static void install(void){
 if(saved)return;
 Class c=NSClassFromString(@"MCBatterySaverMode");SEL s=sel_registerName("currentBatterySaverRestrictions");
 Method m=class_getClassMethod(c,s);
 if(!m){NSLog(@"[InsulationLock] waiting for MCBatterySaverMode");return;}
 char *ret=method_copyReturnType(m);BOOL ok=ret&&ret[0]=='@'&&method_getNumberOfArguments(m)==2;free(ret);
 NSLog(@"[InsulationLock] class=%@ encoding=%s accepted=%d",c,method_getTypeEncoding(m),ok);
 if(!ok)return;
 saved=(void *)method_getImplementation(m);
 class_replaceMethod(object_getClass(c),s,(IMP)replacement,method_getTypeEncoding(m));
}
__attribute__((constructor))static void begin(void){@autoreleasepool{
 if(![NSProcessInfo.processInfo.processName isEqual:@"profiled"])return;
 loadConfig();install();
 int token;notify_register_dispatch("com.doimty.insulation.customcpu.changed",&token,dispatch_get_main_queue(),^(__unused int t){loadConfig();install();});
 [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){install();}];
}}
