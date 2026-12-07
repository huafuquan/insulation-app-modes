#pragma once
// Temporary appmode3 diagnosis. Remove after device qualification; never called in ReadPrefs.
#import <Foundation/Foundation.h>
#import <os/log.h>
#include <dlfcn.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#if __has_feature(ptrauth_calls)
#include <ptrauth.h>
#endif
static const void *INDiagnosticCode(const void *p) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip(p,ptrauth_key_function_pointer);
#else
    return p;
#endif
}

static NSString *INDiagnosticPath;
static int INDiagnosticFD = -1;
static BOOL INDiagnosticStarted;
static NSString *INDiagnosticLast[16];
static os_log_t INDiagnosticLog;
static time_t INDiagnosticDeadline;
static void INDiagnosticEmit(NSString *message) {
    if (INDiagnosticDeadline && time(NULL)>INDiagnosticDeadline) return;
    if (!INDiagnosticLog) INDiagnosticLog=os_log_create("io.github.huafuquan.insulation-appmodes", "appmode3");
    os_log_with_type(INDiagnosticLog,OS_LOG_TYPE_DEFAULT,"%{public}s",message.UTF8String);
    if (INDiagnosticFD < 0) return;
    struct stat st;
    if (fstat(INDiagnosticFD,&st) || st.st_size >= 256*1024) {
        os_log_error(INDiagnosticLog,"file channel stopped: fstat failure or 256KiB cap");
        close(INDiagnosticFD); INDiagnosticFD=-1; return;
    }
    NSData *line=[[NSString stringWithFormat:@"%.0f pid=%d %@\n",NSDate.date.timeIntervalSince1970,getpid(),message] dataUsingEncoding:NSUTF8StringEncoding];
    if (write(INDiagnosticFD,line.bytes,line.length)!=(ssize_t)line.length) {
        int e=errno; close(INDiagnosticFD); INDiagnosticFD=-1;
        os_log_error(INDiagnosticLog,"file channel write failed errno=%d",e);
    }
}
// Main-queue only. Fixed slots retain one small state each, never unbounded history.
static void INDiagnosticState(unsigned slot, NSString *message) {
    if (slot>=16 || [INDiagnosticLast[slot] isEqual:message]) return;
    INDiagnosticLast[slot]=[message copy]; INDiagnosticEmit(message);
}
static NSString *INDiagnosticSymbol(void *p) {
    Dl_info i={}; return p && dladdr(INDiagnosticCode(p),&i) && i.dli_fname ? [NSString stringWithUTF8String:i.dli_fname] : @"absent";
}
static void INDiagnosticStart(void) {
    if (INDiagnosticStarted) return;
    INDiagnosticStarted=YES;
    INDiagnosticDeadline=time(NULL)+15*60; // Per-process 15 minute diagnostic window.
    // Resolve the supported RootHide C API independently of InsulationPrefsPlistPath.
    // The sibling .jbroot path is the devkit install-name convention, not a guessed random root.
    void *handle=NULL; Dl_info own={};
    if (dladdr(INDiagnosticCode((const void *)&INDiagnosticStart),&own) && own.dli_fname) {
        NSString *lib=[[[NSString stringWithUTF8String:own.dli_fname] stringByDeletingLastPathComponent] stringByAppendingPathComponent:@".jbroot/usr/lib/libroothide.dylib"];
        handle=dlopen(lib.fileSystemRepresentation,RTLD_LAZY|RTLD_LOCAL);
    }
    typedef const char *(*Map)(const char *);
    Map map=(Map)(handle ? dlsym(handle,"jbroot_alloc") : NULL);
    if (!map) map=(Map)dlsym(RTLD_DEFAULT,"jbroot_alloc");
    const char *mapped=map ? map("/var/mobile/Library/Logs") : NULL;
    NSString *directory=mapped ? [NSString stringWithUTF8String:mapped] : nil;
    if (mapped) free((void *)mapped);
    NSString *process=NSProcessInfo.processInfo.processName;
    if ([directory isAbsolutePath]) {
        // Do not create or chmod shared directories; bootstrap/mobile owns Library/Logs.
        INDiagnosticPath=[directory stringByAppendingPathComponent:[NSString stringWithFormat:@"InsulationAppModes-appmode3-%@.log",process]];
        INDiagnosticFD=open(INDiagnosticPath.fileSystemRepresentation,O_WRONLY|O_CREAT|O_APPEND|O_CLOEXEC|O_NOFOLLOW,0600);
        if (INDiagnosticFD>=0) {
            struct stat st;
            if (fstat(INDiagnosticFD,&st) || !S_ISREG(st.st_mode) || st.st_nlink!=1 || st.st_uid!=geteuid()) { close(INDiagnosticFD); INDiagnosticFD=-1; errno=EPERM; }
        }
    }
    int error=INDiagnosticPath ? errno : ENOENT;
    INDiagnosticEmit([NSString stringWithFormat:@"appmode3 constructor process=%@ file=%@ fd=%d errno=%d mapper=%@ (no raw-path fallback)",process,INDiagnosticPath ?: @"unresolved",INDiagnosticFD,INDiagnosticFD<0 ? error : 0,INDiagnosticSymbol((void *)map)]);
    // Keep handle loaded: mapped function pointers and ObjC categories may outlive this call.
}
static void INDiagnosticPrefs(NSString *context) {
    void *original=dlsym(RTLD_DEFAULT,"InsulationPrefsPlistPath");
    void *mapper=dlsym(RTLD_DEFAULT,"_Z6jbrootP8NSString");
    NSString *branch=nil;
    NSString *path=INCustomCPUPlistPathDetail(&branch);
    INDiagnosticState(1,[NSString stringWithFormat:@"prefs %@ branch=%@ original=%@ mapper=%@ custom=%@ exists=%d readable=%d",context,branch,INDiagnosticSymbol(original),INDiagnosticSymbol(mapper),path,[[NSFileManager defaultManager] fileExistsAtPath:path],[[NSFileManager defaultManager] isReadableFileAtPath:path]]);
}
