#import <Foundation/Foundation.h>
#import "CustomCPUPreferences.h"
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <ptrauth.h>
#include <stdatomic.h>
#include <stdbool.h>
#include <string.h>

// Only the verified drawing-only yellow predicate, never upstream flags/model data.
typedef bool (*INChartGetter)(void * __attribute__((swift_context))) __attribute__((swiftcall));
typedef void (*INChartHook)(void *, void *, void **);
static _Atomic(INChartGetter) chartOriginal;
static atomic_bool chartEnabled;
static BOOL chartAttempted;

static bool __attribute__((swiftcall)) chartYellow(void *self __attribute__((swift_context))) {
 if(atomic_load_explicit(&chartEnabled,memory_order_relaxed))return false;
 // A broken backend must not turn a missing trampoline into a null call.
 INChartGetter original=atomic_load_explicit(&chartOriginal,memory_order_acquire);
 return original?original(self):false;
}

static void chartReload(void) {
 // Pure read of the unified store: no migration, write, NSProcessInfo or model API.
 BOOL valid=NO;
 NSDictionary *snapshot=INStoreDisk(INCustomCPUPlistPath(),&valid);
 id value=valid?snapshot[@"lpmColor"]:nil;
 atomic_store_explicit(&chartEnabled,[value isKindOfClass:NSNumber.class] && [value boolValue],memory_order_relaxed);
}

static BOOL chartGuard(const struct mach_header_64 *h) {
 static const unsigned char uuid[16]={0xb7,0xc6,0xbe,0x3e,0xa4,0xcf,0x32,0x59,0xae,0xae,0x7e,0x57,0x66,0x79,0x7e,0x6c};
 static const unsigned char yellow[40]={0x7f,0x23,0x03,0xd5,0xfd,0x7b,0xbf,0xa9,0xfd,0x03,0x00,0x91,0x00,0x00,0x80,0xd2,0xea,0xff,0xff,0x97,0x08,0x1c,0x80,0xb9,0x88,0x6a,0x68,0x38,0x00,0x09,0x02,0x53,0xfd,0x7b,0xc1,0xa8,0xff,0x0f,0x5f,0xd6};
 static const unsigned char red[40]={0x7f,0x23,0x03,0xd5,0xfd,0x7b,0xbf,0xa9,0xfd,0x03,0x00,0x91,0x00,0x00,0x80,0xd2,0xf4,0xff,0xff,0x97,0x08,0x1c,0x80,0xb9,0x88,0x6a,0x68,0x38,0x00,0x05,0x01,0x53,0xfd,0x7b,0xc1,0xa8,0xff,0x0f,0x5f,0xd6};
 // Red branch exits before yellow. Yellow false chooses the existing High color.
 static const unsigned char layout[48]={0xe7,0x54,0x00,0x94,0x80,0x00,0x00,0x36,0x28,0x4b,0x2b,0x10,0x1f,0x20,0x03,0xd5,0x08,0x00,0x00,0x14,0xec,0x54,0x00,0x94,0x28,0x4a,0x2b,0x10,0x1f,0x20,0x03,0xd5,0x29,0x4a,0x2b,0x10,0x1f,0x20,0x03,0xd5,0x1f,0x00,0x00,0x72,0x28,0x11,0x88,0x9a};
 if(h->magic!=MH_MAGIC_64 || h->cputype!=CPU_TYPE_ARM64 || (h->cpusubtype & ~CPU_SUBTYPE_MASK)!=CPU_SUBTYPE_ARM64E)return NO;
 const unsigned char *base=(const unsigned char *)h;
 const unsigned char *p=base+sizeof(*h),*end=p+h->sizeofcmds;
 BOOL matched=NO,text=NO;
 for(uint32_t i=0;i<h->ncmds;i++){
  if((size_t)(end-p)<sizeof(struct load_command))return NO;
  const struct load_command *lc=(const void *)p;
  if(lc->cmdsize<sizeof(*lc) || lc->cmdsize>(size_t)(end-p))return NO;
  if(lc->cmd==LC_UUID){if(lc->cmdsize!=sizeof(struct uuid_command))return NO;matched=!memcmp(((const struct uuid_command *)lc)->uuid,uuid,16);}
  if(lc->cmd==LC_SEGMENT_64 && lc->cmdsize>=sizeof(struct segment_command_64)){
   const struct segment_command_64 *s=(const void *)lc;
   if(!strncmp(s->segname,"__TEXT",16) && s->fileoff==0 && s->vmsize>=0x58998 && (s->initprot&5)==5)text=YES;
  }
  p+=lc->cmdsize;
 }
 return matched && text && !memcmp(base+0x58970,yellow,sizeof(yellow)) && !memcmp(base+0x58948,red,sizeof(red)) && !memcmp(base+0x435ac,layout,sizeof(layout));
}

static void chartInstall(void) {
 if(chartAttempted)return;
 for(uint32_t i=0;i<_dyld_image_count();i++){
  const char *name=_dyld_get_image_name(i);
  const char *leaf=name?strrchr(name,'/'):NULL;
  if(!leaf || strcmp(leaf+1,"BatteryUsageUI"))continue;
  const struct mach_header_64 *h=(const void *)_dyld_get_image_header(i);
  if(!chartGuard(h)){chartAttempted=YES;return;}
  // Resolve the existing backend only; never load an additional library.
  void *symbol=dlsym(RTLD_DEFAULT,"MSHookFunction");
  if(!symbol)return;
  INChartHook hook=(INChartHook)ptrauth_sign_unauthenticated(ptrauth_strip(symbol,ptrauth_key_function_pointer),ptrauth_key_function_pointer,0);
  void *rawOriginal=NULL;
  chartAttempted=YES;
  // Keep replacement disabled until the backend publishes its trampoline.
  hook((void *)((uintptr_t)h+0x58970),(void *)ptrauth_strip((void *)chartYellow,ptrauth_key_function_pointer),&rawOriginal);
  // MSHookFunction is synchronous. Its contract requires a valid original on success.
  if(rawOriginal)chartOriginal=(INChartGetter)ptrauth_sign_unauthenticated(ptrauth_strip(rawOriginal,ptrauth_key_function_pointer),ptrauth_key_function_pointer,0);
  chartReload();
  return;
 }
}
static int chartPending, chartComplete;
static void chartQueueInstall(void) {
 if(__atomic_load_n(&chartComplete,__ATOMIC_ACQUIRE))return;
 if(__atomic_exchange_n(&chartPending,1,__ATOMIC_ACQ_REL))return;
 dispatch_async(dispatch_get_main_queue(),^{
  if(!chartAttempted)chartInstall();
  if(chartAttempted)__atomic_store_n(&chartComplete,1,__ATOMIC_RELEASE);
  __atomic_store_n(&chartPending,0,__ATOMIC_RELEASE);
 });
}
static void chartImageAdded(const struct mach_header *h,intptr_t slide) {
 (void)h;(void)slide;
 // Do not call Foundation or the hooking backend under dyld's loader callback.
 chartQueueInstall();
}
void INBatteryChartColorStart(void) {
 if(![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.Preferences"])return;
 dispatch_async(dispatch_get_main_queue(),^{
  static BOOL started;if(started)return;started=YES;
  int token;
  notify_register_dispatch(INCustomCPUNotification,&token,dispatch_get_main_queue(),^(__unused int t){chartReload();chartInstall();});
  [NSNotificationCenter.defaultCenter addObserverForName:NSBundleDidLoadNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *n){chartQueueInstall();}];
  _dyld_register_func_for_add_image(chartImageAdded);
  chartInstall();
 });
}
