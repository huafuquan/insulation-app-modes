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
#include "CustomCPUPreferences.h"
#include "Diagnostic.h"
#include "DiagnosticState.h"

// No raw offset calls, executable writes, substrate, or manually signed IMPs.
struct Manifest {
    uint32_t subtype; uint8_t uuid[16]; uint64_t textAddress, textSize;
    uint8_t sha[32]; uintptr_t dictionaryIMP, prefsReturn;
};
#include "RuntimeManifest.h"
static uint64_t gState;
static uintptr_t gBase, gReturn;
static IMP gNext;
static unsigned gHookReady;
static int gToken = -1, gConfigToken = -1;
static bool gEnabled;
static dispatch_source_t gTimer;
static bool gInstalled;
static unsigned gLast;
static bool gApplied; // Set only after execute notification succeeds.
static unsigned gAttempts;
static bool gRejected;
static dispatch_queue_t gRuntimeQueue;
static uint64_t gHookCalls, gHookCaller, gHookPath, gHookReplacement;
static unsigned gDiagnosticTicks;
static const char *gWaitReason="image-absent";
static void HookSummary(void) {
    ++gDiagnosticTicks;
    INDiagValue("runtime","heartbeat",time(NULL));
    INDiagValue("runtime","hookCalls",__atomic_load_n(&gHookCalls,__ATOMIC_RELAXED));
    INDiagValue("runtime","hookCaller",__atomic_load_n(&gHookCaller,__ATOMIC_RELAXED));
    INDiagValue("runtime","hookPath",__atomic_load_n(&gHookPath,__ATOMIC_RELAXED));
    INDiagValue("runtime","hookReplacement",__atomic_load_n(&gHookReplacement,__ATOMIC_RELAXED));
    if (gDiagnosticTicks % 30 == 0) {
        uint32_t stamp=(uint32_t)(__atomic_load_n(&gState,__ATOMIC_ACQUIRE)>>32);
        INDiagnosticEmit([NSString stringWithFormat:@"lease sample stamp=%u age=%lld",stamp,(long long)time(NULL)-stamp]);
    }
    if (gDiagnosticTicks % 10) return;
    INDiagnosticState(8,[NSString stringWithFormat:@"hook calls=%llu caller=%llu path=%llu replaced=%llu",
        (unsigned long long)__atomic_load_n(&gHookCalls,__ATOMIC_RELAXED),
        (unsigned long long)__atomic_load_n(&gHookCaller,__ATOMIC_RELAXED),
        (unsigned long long)__atomic_load_n(&gHookPath,__ATOMIC_RELAXED),
        (unsigned long long)__atomic_load_n(&gHookReplacement,__ATOMIC_RELAXED)]);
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
    (void)__atomic_load_n(&gHookReady,__ATOMIC_ACQUIRE);
    // The compiler supplies the correct PAC authentication for chained IMP calls.
    __atomic_fetch_add(&gHookCalls,1,__ATOMIC_RELAXED);
    uintptr_t caller = CodeAddress(__builtin_return_address(0));
    id result = ((id (*)(id, SEL, id))gNext)(cls, sel, path);
    if (caller != gReturn) return result;
    __atomic_fetch_add(&gHookCaller,1,__ATOMIC_RELAXED);
    if (![path isKindOfClass:NSString.class] || ![path isEqualToString:gPrefsPath]) return result;
    __atomic_fetch_add(&gHookPath,1,__ATOMIC_RELAXED);
    unsigned mode = Effective();
    if (!mode) return result;
    if (result && ![result isKindOfClass:NSDictionary.class]) return result;
    NSMutableDictionary *copy = result ? [result mutableCopy] : [NSMutableDictionary dictionary];
    // Preserve all original four switches and unknown fields. Never mutate disk/cache input.
    copy[@"thermalPowerMode"] = @[@"", @"off", @"lowPower", @"fullPower"][mode];
    __atomic_fetch_add(&gHookReplacement,1,__ATOMIC_RELAXED);
    return [copy copy];
}
static const char *gValidationReason="header-or-load-commands";
static const Manifest *Validate(const mach_header_64 *h) {
    gValidationReason="header-or-load-commands";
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
    if (!uuid || !text) { gValidationReason="missing-uuid-or-text"; return nullptr; }
    gValidationReason="uuid-subtype-or-text-layout";
    for (const auto &m:kManifest) {
        if ((h->cpusubtype & 0xffffff) != m.subtype || memcmp(uuid,m.uuid,16) || text->addr!=m.textAddress || text->size!=m.textSize) continue;
        uint8_t sha[CC_SHA256_DIGEST_LENGTH];
        // Supplied dylib __TEXT vmaddr is zero. Checked section address/size are pinned.
        CC_SHA256((const uint8_t *)h+m.textAddress,(CC_LONG)m.textSize,sha);
        gValidationReason="text-sha256";
        if (!memcmp(sha,m.sha,32)) {
            const bool e = m.subtype == 2;
            // ObjC selector stubs are outside __text: pin their tail branch as well.
            const uint32_t *stub = (const uint32_t *)((const uint8_t *)h + (e ? 0x9900 : 0x9140));
            const uint32_t expectedE[] = {0xf0000021,0xf9402821,0xf0000011,0x9101e231,0xf9400230,0xd71f0a11};
            const uint32_t expectedA[] = {0xf0000021,0xf9402821,0xf0000010,0xf9403e10,0xd61f0200};
            if (memcmp(stub,e ? expectedE : expectedA,e ? sizeof(expectedE) : sizeof(expectedA))) { gValidationReason="selector-stub"; return nullptr; }
            return &m;
        }
    }
    return nullptr;
}
static void ApplyIfChanged(void) {
    if (!gInstalled) return;
    unsigned mode=Effective();
    if (gApplied && mode==gLast) return;
    // Recovery/reinstall must re-apply even when the effective mode is unchanged.
    // Commit the deduplication state only after notify_post succeeds; failures retry
    // on the next refresh/timer tick. Never modify the preference plist or toggles.
    int status=notify_post("com.doimty.insulation-executePuppetEvent");
    INDiagValue("runtime","applyTime",time(NULL));
    INDiagValue("runtime","applyStatus",status);
    INDiagValue("runtime","applySent",status==NOTIFY_STATUS_OK);
    if (status==NOTIFY_STATUS_OK) { gLast=mode; gApplied=true; }
    INDiagnosticState(5,[NSString stringWithFormat:@"apply effective=%u notify_post=%d applied=%d",mode,status,gApplied]);
}
static void ConfigChanged(void) {
    INDiagnosticPrefs(@"runtime");
    INDiagValue("runtime","configReadable",[[NSFileManager defaultManager] isReadableFileAtPath:INCustomCPUPlistPath()]);
    NSDictionary *p = INCustomCPURead();
    id enabled = p[INCustomCPUEnabledKey];
    bool on = [enabled respondsToSelector:@selector(boolValue)] && [enabled boolValue];
    __atomic_store_n(&gEnabled, on, __ATOMIC_RELEASE);
    INDiagValue("runtime","enabled",on);
    INDiagnosticState(2,[NSString stringWithFormat:@"enabled=%d",on]);
    // Disable takes effect independently of Observer. Enabled mode still requires a live lease.
    __atomic_store_n(&gState, 0, __ATOMIC_RELEASE);
    ApplyIfChanged();
}
static void Refresh(void) {
    uint64_t state=0;
    int status=gToken<0 ? -1 : (int)notify_get_state(gToken,&state);
    if (status!=NOTIFY_STATUS_OK) state=0;
    __atomic_store_n(&gState, state, __ATOMIC_RELEASE);
    INDiagValue("runtime","lease",state);
    INDiagValue("runtime","stateGet",status);
    INDiagValue("runtime","effective",Effective());
    uint32_t stamp=(uint32_t)(state>>32); time_t now=time(NULL);
    const char *lease=!stamp ? "empty" : stamp>now ? "future" : (uint64_t)now-stamp>=IN_RUNTIME_TTL ? "expired" : "live";
    INDiagnosticState(6,[NSString stringWithFormat:@"state get=%d code=%u reserved=%d lease=%s enabled=%d effective=%u",status,(unsigned)(state&3),(state&0xfffffffcULL)!=0,lease,__atomic_load_n(&gEnabled,__ATOMIC_ACQUIRE),Effective()]);
    ApplyIfChanged();
}
static void TryInstall(void) {
    if (gInstalled || gRejected) return;
    if (gAttempts < UINT32_MAX) ++gAttempts;
    INDiagValue("runtime","attempts",gAttempts);
    if (gAttempts==60) INDiagnosticEmit([NSString stringWithFormat:@"install final-attempt wait=%s",gWaitReason]);
    for (uint32_t i=0;i<_dyld_image_count();i++) {
        const char *name=_dyld_get_image_name(i);
        const char *base=name ? strrchr(name,'/') : nullptr;
        if (!base || strcmp(base+1,"insulation.dylib")) continue;
        const auto *h=(const mach_header_64 *)_dyld_get_image_header(i);
        INDiagnosticState(3,[NSString stringWithFormat:@"install image=%s subtype=%u",name,(unsigned)(h->cpusubtype&0xffffff)]);
        const Manifest *m=Validate(h);
        if (!m) { gRejected=true;
            unsigned reason=!strcmp(gValidationReason,"header-or-load-commands") ? 1 : !strcmp(gValidationReason,"missing-uuid-or-text") ? 2 : !strcmp(gValidationReason,"uuid-subtype-or-text-layout") ? 3 : !strcmp(gValidationReason,"text-sha256") ? 4 : 5;
            INDiagValue("runtime","rejection",reason); INDiagnosticEmit([NSString stringWithFormat:@"install blocked=%s disabled",gValidationReason]); return; }
        Method method=class_getClassMethod(NSDictionary.class,@selector(dictionaryWithContentsOfFile:));
        IMP current=method ? method_getImplementation(method) : nullptr;
        // Wait until original constructor has installed its own dictionary hook.
        // Also reject other addons' hook chains instead of clobbering an unknown IMP.
        if (CodeAddress((const void *)current)!=(uintptr_t)h+m->dictionaryIMP) {
            gWaitReason="unexpected-dictionary-IMP";
            INDiagValue("runtime","wait",2);
            Dl_info info={}; uintptr_t address=CodeAddress((const void *)current);
            dladdr((const void *)address,&info);
            INDiagnosticState(4,[NSString stringWithFormat:@"install wait=unexpected-IMP owner=%s offset=0x%llx expected=0x%llx",info.dli_fname ?: "unknown",(unsigned long long)(address-(uintptr_t)info.dli_fbase),(unsigned long long)m->dictionaryIMP]);
            continue;
        }
        gBase=(uintptr_t)h; gReturn=gBase+m->prefsReturn;
        gPrefsPath=PrefsPath();
        INDiagnosticEmit([NSString stringWithFormat:@"runtime canonical-original-prefs=%@ mapper=%@",gPrefsPath,INDiagnosticSymbol(dlsym(RTLD_DEFAULT,"_Z6jbrootP8NSString"))]);
        gNext=current;
        __atomic_store_n(&gHookReady,1,__ATOMIC_RELEASE);
        IMP previous=method_setImplementation(method,(IMP)ReadPrefs);
        if (previous!=current) {
            method_setImplementation(method,previous);
            gRejected=true; INDiagValue("runtime","rejection",6); INDiagnosticEmit(@"install blocked=competing-hook disabled"); return;
        }
        gInstalled=true;
        INDiagValue("runtime","installed",1);
        INDiagnosticEmit(@"install success=verified-memory-only-full-mode-adapter");
        Refresh();
        return;
    }
}
__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        if (![NSProcessInfo.processInfo.processName isEqualToString:@"thermalmonitord"]) return;
        time_t constructorTime=time(NULL);
        // Serialize initialization, notification and retry work independently of the daemon main queue.
        // No dyld callback or constructor-time dlopen. Keep integrity failures terminal;
        // transient image/IMP absence retries at the bounded one-second poll indefinitely.
        gRuntimeQueue=dispatch_queue_create("com.doimty.insulation.runtime",DISPATCH_QUEUE_SERIAL);
        dispatch_async(gRuntimeQueue, ^{
            INDiagValue("runtime","constructor",constructorTime);
            INDiagValue("runtime","initialized",time(NULL));
            INDiagValue("runtime","installed",0);
            INDiagValue("runtime","wait",1);
            INDiagnosticStart();
            INDiagnosticEmit(@"runtime serial-queue initialization reached");
            ConfigChanged();
            int configStatus=notify_register_dispatch(INCustomCPUNotification,&gConfigToken,gRuntimeQueue,^(int){ ConfigChanged(); });
            int stateStatus=notify_register_dispatch(IN_RUNTIME_NOTIFY,&gToken,gRuntimeQueue,^(int){ Refresh(); });
            INDiagValue("runtime","registerConfig",configStatus);
            INDiagValue("runtime","registerState",stateStatus);
            if (stateStatus!=NOTIFY_STATUS_OK) gToken=-1;
            INDiagnosticEmit([NSString stringWithFormat:@"notify register config=%d state=%d",configStatus,stateStatus]);
            gTimer=dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER,0,0,gRuntimeQueue);
            dispatch_source_set_timer(gTimer,dispatch_time(DISPATCH_TIME_NOW,0),NSEC_PER_SEC,NSEC_PER_SEC/10);
            dispatch_source_set_event_handler(gTimer,^{ @autoreleasepool {
                TryInstall(); Refresh(); HookSummary();

            } });
            dispatch_resume(gTimer);
        });
    }
}
