#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <sys/utsname.h>
#import <pthread.h>
#import <stdatomic.h>
#import "CustomCPUPreferences.h"
#include <sys/sysctl.h>
// No code patching APIs; method dispatch only. Scope lives on each caller's stack.
typedef struct LPMScope { struct LPMScope *previous; } LPMScope;
static pthread_key_t LPMScopeKey;
static BOOL LPMKeyReady;
static atomic_bool LPMEnabled;
static BOOL (*LPMOriginalQuery)(id,SEL);
static void (*LPMOriginalPower)(id,SEL,id);
static id LPMProcessInfo;
static BOOL LPMQuery(id self,SEL cmd) {
    LPMScope *scope=LPMKeyReady ? pthread_getspecific(LPMScopeKey) : NULL;
    if(atomic_load_explicit(&LPMEnabled,memory_order_acquire) && scope && self==LPMProcessInfo) {
        return NO;
    }
    return LPMOriginalQuery(self,cmd);
}
static void LPMPower(id self,SEL cmd,id notification) {
    if(!atomic_load_explicit(&LPMEnabled,memory_order_acquire)) {LPMOriginalPower(self,cmd,notification);return;}
    LPMScope scope={.previous=pthread_getspecific(LPMScopeKey)};
    if(pthread_setspecific(LPMScopeKey,&scope)!=0) {LPMOriginalPower(self,cmd,notification);return;}
    @try { LPMOriginalPower(self,cmd,notification); }
    @finally {
        // Restoration uses existing pthread key storage. If this fails, disable scope globally.
        if(pthread_setspecific(LPMScopeKey,scope.previous)!=0) {
            atomic_store_explicit(&LPMEnabled,false,memory_order_release);
        }
    }
}
static BOOL LPMQuartzCoreMatches(IMP imp) {
    const uint8_t expected[16]={0xe0,0xe4,0x7b,0x5d,0x28,0x05,0x36,0x1d,0x88,0xc4,0x87,0x50,0x02,0xb0,0x24,0x4d};
    for(uint32_t i=0;i<_dyld_image_count();i++) {
        const char *name=_dyld_get_image_name(i);
        if(!name || strcmp(name,"/System/Library/Frameworks/QuartzCore.framework/QuartzCore"))continue;
        const struct mach_header_64 *h=(const void *)_dyld_get_image_header(i);
        if(!h || h->magic!=MH_MAGIC_64 || h->sizeofcmds>65536)return NO;
        const uint8_t *p=(const void *)(h+1),*end=p+h->sizeofcmds; BOOL uuid=NO;
        for(uint32_t j=0;j<h->ncmds;j++) {
            if(end-p<(ptrdiff_t)sizeof(struct load_command))return NO;
            const struct load_command *c=(const void *)p;
            if(c->cmdsize<sizeof(*c) || c->cmdsize>(size_t)(end-p))return NO;
            if(c->cmd==LC_UUID && c->cmdsize==sizeof(struct uuid_command))uuid=!memcmp(((const struct uuid_command *)c)->uuid,expected,16);
            p+=c->cmdsize;
        }
        // Class method may already have another tweak's wrapper; reject rather than chain unknown scope.
        uintptr_t raw=(uintptr_t)imp;
#if __has_feature(ptrauth_calls)
        raw=(uintptr_t)__builtin_ptrauth_strip(imp,0);
#endif
        return uuid && raw==(uintptr_t)h+0x27a290;
    }
    return NO;
}
static NSString *LPMConfigPath(void) {
 // RootHide creates .jbroot beside injected libraries. Resolve only this image's
 // generated link, never scan random .jbroot-* directories or persist guessed roots.
 Dl_info image={0};
 if(dladdr((const void *)&LPMConfigPath,&image) && image.dli_fname) {
  NSString *base=[[NSString stringWithUTF8String:image.dli_fname] stringByDeletingLastPathComponent];
  NSString *root=[[base stringByAppendingPathComponent:@".jbroot"] stringByResolvingSymlinksInPath];
  NSString *path=[root stringByAppendingPathComponent:@"var/mobile/Library/Preferences/com.doimty.insulation-customcpu.plist"];
  if([NSFileManager.defaultManager fileExistsAtPath:path]) return path;
 }
 return INCustomCPUPlistPath();
}
static void LPMReload(void) {
 atomic_store_explicit(&LPMEnabled,[[NSDictionary dictionaryWithContentsOfFile:LPMConfigPath()][@"lpmRefresh"] boolValue],memory_order_release);
}
__attribute__((constructor)) static void LPMInstall(void) {
    @autoreleasepool {
        if(!getprogname() || strcmp(getprogname(),"backboardd"))return;
        struct utsname u={0};char build[64]={0};size_t n=sizeof(build);
        if(uname(&u)!=0 || strcmp(u.machine,"iPhone15,3") || sysctlbyname("kern.osversion",build,&n,NULL,0)!=0 || strcmp(build,"20C65")) {return;}
        Class display=objc_getClass("CAWindowServerDisplay");
        Method power=class_getInstanceMethod(display,sel_registerName("powerStateDidChange:"));
        LPMProcessInfo=[NSProcessInfo processInfo];
        Class info=object_getClass(LPMProcessInfo);
        Method query=class_getInstanceMethod(info,@selector(isLowPowerModeEnabled));
        if(!power || !query || strcmp(method_getTypeEncoding(power),"v24@0:8@16") || strcmp(method_getTypeEncoding(query),"B16@0:8")) {return;}
        if(!LPMQuartzCoreMatches(method_getImplementation(power))) {return;}
        if(pthread_key_create(&LPMScopeKey,NULL)!=0) {return;}
        LPMKeyReady=YES;
        LPMOriginalQuery=(void *)method_getImplementation(query);
        LPMOriginalPower=(void *)method_getImplementation(power);
        // Add on concrete singleton class to avoid mutating a superclass's method table.
        if(!class_addMethod(info,@selector(isLowPowerModeEnabled),(IMP)LPMQuery,method_getTypeEncoding(query)))
            LPMOriginalQuery=(void *)method_setImplementation(query,(IMP)LPMQuery);
        LPMOriginalPower=(void *)method_setImplementation(power,(IMP)LPMPower);
        LPMReload();
        int token;
        notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){LPMReload();});
    }
}
