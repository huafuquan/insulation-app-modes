#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <CommonCrypto/CommonDigest.h>
#import <dispatch/dispatch.h>
#import <notify.h>
#include <string.h>
#include <dlfcn.h>
#if __has_feature(ptrauth_calls)
#include <ptrauth.h>
#endif
#include "SharedState.h"
#include "DiagnosticState.h"
#include "CustomCPUPreferences.h"

// No raw offset calls, executable writes, substrate, or manually signed IMPs.
struct Manifest {
    uint32_t subtype; uint8_t uuid[16]; uint64_t textAddress, textSize;
    uint8_t sha[32]; uintptr_t dictionaryIMP, prefsReturn;
};
#include "RuntimeManifest.h"
static uint64_t gState;
static uintptr_t gBase, gReturn;
static IMP gNext;
static int gToken = -1, gConfigToken = -1;
static bool gEnabled;
static dispatch_source_t gTimer;
static bool gInstalled;
static unsigned gLast;
static unsigned gAttempts;
static bool gRejected, gApplied;
static dispatch_queue_t gWork;
static uint64_t gCalls, gCaller, gPath, gReplace;
static void Snapshot(void) {
    INDiagValue("runtime","heartbeat",time(NULL));
    INDiagValue("runtime","installed",gInstalled);
    INDiagValue("runtime","attempts",gAttempts);
    INDiagValue("runtime","rejected",gRejected);
    INDiagValue("runtime","hookCalls",__atomic_load_n(&gCalls,__ATOMIC_RELAXED));
    INDiagValue("runtime","hookCaller",__atomic_load_n(&gCaller,__ATOMIC_RELAXED));
    INDiagValue("runtime","hookPath",__atomic_load_n(&gPath,__ATOMIC_RELAXED));
    INDiagValue("runtime","hookReplacement",__atomic_load_n(&gReplace,__ATOMIC_RELAXED));
}
static uintptr_t CodeAddress(const void *p) {
#if __has_feature(ptrauth_calls)
    return (uintptr_t)ptrauth_strip(p, ptrauth_key_function_pointer);
#else
    return (uintptr_t)p;
#endif
}
static unsigned Effective(void) {
    if (!__atomic_load_n(&gEnabled, __ATOMIC_ACQUIRE)) return 0;
    time_t now = time(NULL);
    return now > 0 && (uint64_t)now <= UINT32_MAX ? INRuntimeMode(__atomic_load_n(&gState, __ATOMIC_ACQUIRE), (uint32_t)now) : 0;
}
// Exact canonical paths only; no suffix/prefix matching and no /System reads affected.
static NSString *PrefsPath(void) {
    NSString *p = @"/var/mobile/Library/Preferences/com.doimty.insulation-prefs.plist";
    NSString *(*map)(NSString *) = (NSString *(*)(NSString *))dlsym(RTLD_DEFAULT, "_Z6jbrootP8NSString");
    NSString *mapped = map ? map(p) : nil;
    return [mapped isKindOfClass:NSString.class] && mapped.length ? mapped : p;
}
static NSString *gPrefsPath;
__attribute__((noinline)) static id ReadPrefs(id cls, SEL sel, NSString *path) {
    // The compiler supplies the correct PAC authentication for chained IMP calls.
    uintptr_t caller = CodeAddress(__builtin_return_address(0));
    __atomic_fetch_add(&gCalls,1,__ATOMIC_RELAXED);
    if (caller==gReturn) __atomic_fetch_add(&gCaller,1,__ATOMIC_RELAXED);
    id result = ((id (*)(id, SEL, id))gNext)(cls, sel, path);
    if (caller != gReturn || ![path isKindOfClass:NSString.class] ||
        ![path isEqualToString:gPrefsPath]) return result;
    __atomic_fetch_add(&gPath,1,__ATOMIC_RELAXED);
    unsigned mode = Effective();
    if (!mode) return result;
    if (result && ![result isKindOfClass:NSDictionary.class]) return result;
    NSMutableDictionary *copy = result ? [result mutableCopy] : [NSMutableDictionary dictionary];
    // Preserve all original four switches and unknown fields. Never mutate disk/cache input.
    __atomic_fetch_add(&gReplace,1,__ATOMIC_RELAXED);
    copy[@"thermalPowerMode"] = @[@"", @"off", @"lowPower", @"fullPower"][mode];
    return [copy copy];
}
static const Manifest *Validate(const mach_header_64 *h) {
    if (h->magic != MH_MAGIC_64 || h->cputype != CPU_TYPE_ARM64 || h->sizeofcmds > 1024*1024) return nullptr;
    const uint8_t *end = (const uint8_t *)(h+1) + h->sizeofcmds;
    const load_command *lc = (const load_command *)(h+1);
    const uint8_t *uuid = nullptr; const section_64 *text = nullptr;
    for (uint32_t i=0;i<h->ncmds;i++) {
        if ((const uint8_t *)lc + sizeof(*lc) > end || lc->cmdsize < sizeof(*lc) || (const uint8_t *)lc + lc->cmdsize > end) return nullptr;
        if (lc->cmd == LC_UUID && lc->cmdsize == sizeof(uuid_command)) uuid = ((const uuid_command *)lc)->uuid;
        if (lc->cmd == LC_SEGMENT_64 && lc->cmdsize >= sizeof(segment_command_64)) {
            const auto *seg = (const segment_command_64 *)lc;
            if (seg->nsects > (lc->cmdsize-sizeof(*seg))/sizeof(section_64)) return nullptr;
            const auto *s = (const section_64 *)(seg+1);
            for (uint32_t j=0;j<seg->nsects;j++)
                if (!strncmp(s[j].sectname,"__text",16) && !strncmp(s[j].segname,"__TEXT",16)) text=&s[j];
        }
        lc=(const load_command *)((const uint8_t *)lc+lc->cmdsize);
    }
    if (!uuid || !text) return nullptr;
    for (const auto &m:kManifest) {
        if ((h->cpusubtype & 0xffffff) != m.subtype || memcmp(uuid,m.uuid,16) || text->addr!=m.textAddress || text->size!=m.textSize) continue;
        uint8_t sha[CC_SHA256_DIGEST_LENGTH];
        // Supplied dylib __TEXT vmaddr is zero. Checked section address/size are pinned.
        CC_SHA256((const uint8_t *)h+m.textAddress,(CC_LONG)m.textSize,sha);
        if (!memcmp(sha,m.sha,32)) {
            const bool e = m.subtype == 2;
            // ObjC selector stubs are outside __text: pin their tail branch as well.
            const uint32_t *stub = (const uint32_t *)((const uint8_t *)h + (e ? 0x9900 : 0x9140));
            const uint32_t expectedE[] = {0xf0000021,0xf9402821,0xf0000011,0x9101e231,0xf9400230,0xd71f0a11};
            const uint32_t expectedA[] = {0xf0000021,0xf9402821,0xf0000010,0xf9403e10,0xd61f0200};
            if (memcmp(stub,e ? expectedE : expectedA,e ? sizeof(expectedE) : sizeof(expectedA))) return nullptr;
            return &m;
        }
    }
    return nullptr;
}
static void ApplyIfChanged(void) {
    if (!gInstalled) return;
    unsigned mode=Effective();
    if (gApplied && mode==gLast) return;
    // Original handler reloads prefs and serializes full existing apply + applySoon.
    // Do not call anonymous functions by offset (arm64e PAC unsafe).
    int status=notify_post("com.doimty.insulation-executePuppetEvent");
    INDiagValue("runtime","applyStatus",status);
    INDiagValue("runtime","effective",mode);
    if (status==NOTIFY_STATUS_OK) { gLast=mode; gApplied=true; }
}
static void ConfigChanged(void) {
    NSDictionary *p = INCustomCPURead();
    id enabled = p[INCustomCPUEnabledKey];
    bool on = [enabled respondsToSelector:@selector(boolValue)] && [enabled boolValue];
    __atomic_store_n(&gEnabled, on, __ATOMIC_RELEASE);
    // Disable takes effect independently of Observer. Enabled mode still requires a live lease.
    __atomic_store_n(&gState, 0, __ATOMIC_RELEASE);
    ApplyIfChanged();
}
static void Refresh(void) {
    uint64_t state=0;
    if (gToken<0 || notify_get_state(gToken,&state)!=NOTIFY_STATUS_OK) state=0;
    __atomic_store_n(&gState, state, __ATOMIC_RELEASE);
    ApplyIfChanged();
}
static void TryInstall(void) {
    if (gInstalled || gRejected) return;
    if (gAttempts<UINT32_MAX) ++gAttempts;
    for (uint32_t i=0;i<_dyld_image_count();i++) {
        const char *name=_dyld_get_image_name(i);
        const char *base=name ? strrchr(name,'/') : nullptr;
        if (!base || strcmp(base+1,"insulation.dylib")) continue;
        const auto *h=(const mach_header_64 *)_dyld_get_image_header(i);
        const Manifest *m=Validate(h);
        if (!m) { gRejected=true; NSLog(@"[InsulationCustomRuntime] UUID/code mismatch; disabled"); return; }
        Method method=class_getClassMethod(NSDictionary.class,@selector(dictionaryWithContentsOfFile:));
        IMP current=method ? method_getImplementation(method) : nullptr;
        // Wait until original constructor has installed its own dictionary hook.
        // Also reject other addons' hook chains instead of clobbering an unknown IMP.
        if (CodeAddress((const void *)current)!=(uintptr_t)h+m->dictionaryIMP) continue;
        gBase=(uintptr_t)h; gReturn=gBase+m->prefsReturn;
        gPrefsPath=PrefsPath();
        gNext=current;
        IMP previous=method_setImplementation(method,(IMP)ReadPrefs);
        if (previous!=current) {
            method_setImplementation(method,previous);
            gRejected=true; NSLog(@"[InsulationCustomRuntime] competing hook; disabled"); return;
        }
        gInstalled=true;
        NSLog(@"[InsulationCustomRuntime] verified memory-only full-mode adapter installed");
        Refresh();
        return;
    }
}
__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        if (![NSProcessInfo.processInfo.processName isEqualToString:@"thermalmonitord"]) return;
        // Defer constructor work on one owning queue, independent of daemon main-loop servicing.
        // Reuse the existing 1s timer for late image/IMP arrival; integrity rejection stays terminal.
        gWork=dispatch_queue_create("com.doimty.insulation.a5.runtime",DISPATCH_QUEUE_SERIAL);
        dispatch_async(gWork, ^{
            ConfigChanged();
            notify_register_dispatch(INCustomCPUNotification,&gConfigToken,gWork,^(int){ ConfigChanged(); });
            if (notify_register_dispatch(IN_RUNTIME_NOTIFY,&gToken,gWork,^(int){ Refresh(); })!=NOTIFY_STATUS_OK) gToken=-1;
            gTimer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,gWork);
            dispatch_source_set_timer(gTimer,dispatch_time(DISPATCH_TIME_NOW,0),NSEC_PER_SEC,NSEC_PER_SEC/10);
            dispatch_source_set_event_handler(gTimer,^{ @autoreleasepool { TryInstall(); Refresh(); Snapshot(); } });
            dispatch_resume(gTimer);
        });
    }
}
