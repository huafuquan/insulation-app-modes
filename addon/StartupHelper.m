#import <Foundation/Foundation.h>
#include <mach-o/dyld.h>
#include <limits.h>
#include <unistd.h>
#include <sys/resource.h>
#import "StartupSave.h"

// One-shot stdin/stdout protocol, no command/path arguments, no network listener.
// Resolve the installation's current randomized root from our own executable.
static NSString *INHelperRootForExecutable(NSString *executable) {
    NSString *suffix = @"/usr/libexec/insulation-startup-save";
    if (![executable hasSuffix:suffix]) return nil;
    NSString *root = [executable substringToIndex:executable.length-suffix.length];
    // RootHide bootstrap tools can resolve their installed path as /usr/libexec/...
    // in the bootstrap namespace, where the current jbroot is /. No old-root scan.
    if (root.length == 0) return @"/";
    if (![root.lastPathComponent hasPrefix:@".jbroot-"] || root.lastPathComponent.length != 24) return nil;
    return root;
}
static NSString *INHelperRoot(void) {
    char raw[PATH_MAX], resolved[PATH_MAX]; uint32_t size = sizeof(raw);
    if (_NSGetExecutablePath(raw, &size) || !realpath(raw, resolved)) return nil;
    return INHelperRootForExecutable(@(resolved));
}
static NSString *INHelperTarget(NSString *root) {
    return [root stringByAppendingPathComponent:@"mnt/var/db/com.apple.xpc.launchd/disabled.plist"];
}
static int INHelperParent(NSString *root, BOOL *valid) {
    // Walk every fixed component without symlinks. Hold directory descriptors through save.
    int directory = open(root.fileSystemRepresentation, O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
    for (NSString *component in @[@"mnt", @"var", @"db", @"com.apple.xpc.launchd"]) {
        int next = directory < 0 ? -1 : openat(directory, component.UTF8String, O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
        if (directory >= 0) close(directory); directory = next;
        if (directory < 0) return -1;
    }
    NSString *path = INHelperTarget(root);
    struct stat parent, namedParent;
    BOOL parentOK = fstat(directory, &parent)==0 && stat(path.stringByDeletingLastPathComponent.fileSystemRepresentation, &namedParent)==0 && parent.st_dev==namedParent.st_dev && parent.st_ino==namedParent.st_ino && parent.st_uid==0 && !(parent.st_mode & 0022);
    *valid = parentOK; return directory;
}
static NSString *INHelperIdentity(void) {
    return [NSString stringWithFormat:@"uid=%u euid=%u gid=%u egid=%u",getuid(),geteuid(),getgid(),getegid()];
}
static void INHelperStat(NSMutableString *text, NSString *path, BOOL link) {
    struct stat st; errno=0; int rc=link ? lstat(path.fileSystemRepresentation,&st) : stat(path.fileSystemRepresentation,&st); int e=errno;
    [text appendFormat:@"%@ rc=%d errno=%d (%s)",link ? @"lstat" : @"stat",rc,e,strerror(e)];
    if (!rc) [text appendFormat:@" dev=%llu ino=%llu uid=%u gid=%u mode=%o flags=0x%x size=%lld mtime=%lld",(unsigned long long)st.st_dev,(unsigned long long)st.st_ino,st.st_uid,st.st_gid,st.st_mode,st.st_flags,(long long)st.st_size,(long long)st.st_mtime];
    [text appendString:@"\n"];
}
static NSDictionary *INHelperDiagnose(NSString *root, NSString *initial) {
    NSMutableString *text=[NSMutableString stringWithFormat:@"Insulation startup5 diagnostic\nentry %@\ncurrent %@\nroot=%@\ntarget=%@\n",initial,INHelperIdentity(),root,INHelperTarget(root)];
    [text appendFormat:@"system=%@\n",NSProcessInfo.processInfo.operatingSystemVersionString];
    for(NSString *candidate in @[@"/bin/launchctl",@"/usr/bin/launchctl",[root stringByAppendingPathComponent:@"bin/launchctl"],[root stringByAppendingPathComponent:@"usr/bin/launchctl"]]) {
        char actual[PATH_MAX]; errno=0; char *found=realpath(candidate.fileSystemRepresentation,actual); int e=errno;
        [text appendFormat:@"launchctl candidate=%@ resolved=%s realpath_errno=%d exists=%d executable=%d\n",candidate,found ? actual : "unavailable",e,access(candidate.fileSystemRepresentation,F_OK)==0,access(candidate.fileSystemRepresentation,X_OK)==0];
    }
    [text appendString:@"service capability metadata only; no launchctl command executed; loaded != running PID\n"];
    char executable[PATH_MAX]; uint32_t n=sizeof(executable); int er=_NSGetExecutablePath(executable,&n);
    [text appendFormat:@"executable rc=%d path=%s\n",er,er ? "unavailable" : executable];
    NSString *path=INHelperTarget(root); char resolved[PATH_MAX]; errno=0; char *rp=realpath(path.fileSystemRepresentation,resolved); int re=errno;
    [text appendFormat:@"realpath=%s errno=%d (%s)\n",rp ? resolved : "unavailable",re,strerror(re)];
    INHelperStat(text,path,YES); INHelperStat(text,path,NO);
    BOOL valid=NO; errno=0; int directory=INHelperParent(root,&valid); int pe=errno;
    [text appendFormat:@"production-parent fd=%d valid=%d errno=%d (%s)\n",directory,valid,pe,strerror(pe)];
    if(directory>=0)close(directory);
    // Fixed-path, bounded flag matrix: open/fstat/close only. No write/create/truncate.
    const int probeFlags[] = {O_RDONLY|O_NOFOLLOW|O_CLOEXEC, O_RDWR,
        O_RDWR|O_NOFOLLOW, O_RDWR|O_CLOEXEC, O_RDWR|O_NOFOLLOW|O_CLOEXEC};
    NSArray<NSString *> *probeNames = @[@"O_RDONLY|O_NOFOLLOW|O_CLOEXEC", @"O_RDWR",
        @"O_RDWR|O_NOFOLLOW", @"O_RDWR|O_CLOEXEC", @"O_RDWR|O_NOFOLLOW|O_CLOEXEC"];
    [text appendString:@"fixed-target open flag matrix; no write/create/truncate; an O_RDWR descriptor alone is not a save test\n"];
    for(NSUInteger probe=0; probe<sizeof(probeFlags)/sizeof(probeFlags[0]); probe++) {
        errno=0; int fd=open(path.fileSystemRepresentation,probeFlags[probe]); int e=errno;
        [text appendFormat:@"open %@ flags=0x%x fd=%d errno=%d (%s)\n",probeNames[probe],probeFlags[probe],fd,e,strerror(e)];
        if(fd>=0) { struct stat st; errno=0; int rc=fstat(fd,&st); int fe=errno;
            [text appendFormat:@"fstat rc=%d errno=%d",rc,fe];
            if(!rc)[text appendFormat:@" dev=%llu ino=%llu flags=0x%x size=%lld mtime=%lld",(unsigned long long)st.st_dev,(unsigned long long)st.st_ino,st.st_flags,(long long)st.st_size,(long long)st.st_mtime];
            [text appendString:@"\n"]; close(fd);
        }
    }
    INHelperStat(text,path,NO);
    return @{@"ok":@YES,@"message":text};
}
static NSDictionary *INHelperHandle(NSDictionary *request, NSString *root) {
    if (![request isKindOfClass:NSDictionary.class] || request.count != 5) return @{ @"ok":@NO, @"message":@"无效请求" };
    NSData *expected = request[@"expected"]; NSDictionary *updates = request[@"updates"]; NSArray *removals = request[@"removals"];
    if (![expected isKindOfClass:NSData.class] || expected.length > 8*1024*1024 || ![updates isKindOfClass:NSDictionary.class] || ![removals isKindOfClass:NSArray.class] || ![request[@"device"] isKindOfClass:NSNumber.class] || ![request[@"inode"] isKindOfClass:NSNumber.class]) return @{ @"ok":@NO, @"message":@"无效请求类型" };
    NSMutableDictionary *records = [[NSPropertyListSerialization propertyListWithData:expected options:NSPropertyListMutableContainers format:NULL error:NULL] mutableCopy];
    if (![records isKindOfClass:NSMutableDictionary.class]) return @{ @"ok":@NO, @"message":@"无效原始字典" };
    for (id key in [updates.allKeys arrayByAddingObjectsFromArray:removals]) {
        if (![key isKindOfClass:NSString.class] || ![key length] || [key length]>1024 || [key rangeOfCharacterFromSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].location != NSNotFound) return @{ @"ok":@NO, @"message":@"label 无效" };
        id old = records[key];
        if (old && CFGetTypeID((__bridge CFTypeRef)old) != CFBooleanGetTypeID()) return @{ @"ok":@NO, @"message":@"拒绝编辑非布尔键" };
    }
    for (id key in updates) if (CFGetTypeID((__bridge CFTypeRef)updates[key]) != CFBooleanGetTypeID()) return @{ @"ok":@NO, @"message":@"值必须为布尔值" };
    for (id key in removals) [records removeObjectForKey:key];
    [records addEntriesFromDictionary:updates];
    BOOL parentOK=NO; int directory=INHelperParent(root,&parentOK);
    if(directory<0)return @{ @"ok":@NO, @"message":@"固定目标父目录不可用或含符号链接；未保存" };
    NSString *path=INHelperTarget(root);
    NSString *message = nil;
    BOOL ok = parentOK && INStartupSave(path, expected, records, [request[@"device"] unsignedLongLongValue], [request[@"inode"] unsignedLongLongValue], &message);
    close(directory);
    return @{ @"ok":@(ok), @"message":message ?: @"目标父目录身份/权限不符合要求；未保存" };
}
#ifndef IN_STARTUP_HELPER_TEST
int main(int argc, char **argv) { @autoreleasepool {
    BOOL diagnostic = argc==2 && strcmp(argv[1],"--diagnose")==0;
    NSString *initial=INHelperIdentity();
    alarm(20); umask(0077); struct rlimit core = {0,0}; setrlimit(RLIMIT_CORE, &core);
    errno=0;
    if ((!diagnostic && argc != 1) || (getuid()!=501 && getuid()!=0) || geteuid()!=0 || setgid(0) || setuid(0)) {
        NSString *failure=[NSString stringWithFormat:@"Insulation startup5 diagnostic preflight failed\nentry %@\ncurrent %@\nerrno=%d (%s)\n",initial,INHelperIdentity(),errno,strerror(errno)];
        if(diagnostic)fputs(failure.UTF8String,stdout);
        else { NSData *data=[NSPropertyListSerialization dataWithPropertyList:@{@"ok":@NO,@"message":failure} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL]; fwrite(data.bytes,1,data.length,stdout); }
        return 77;
    }
    // Darwin has no portable clearenv; replace the process environment with a fixed empty vector.
    extern char **environ; static char *emptyEnvironment[] = {NULL}; environ = emptyEnvironment;
    setenv("HOME", "/var/root", 1);
    NSString *root = INHelperRoot();
    NSString *rootFailure=nil;
    if(!root) {
        char raw[PATH_MAX], actual[PATH_MAX]; uint32_t size=sizeof(raw); int rc=_NSGetExecutablePath(raw,&size); errno=0;
        char *resolved=rc ? NULL : realpath(raw,actual); int e=errno;
        rootFailure=[NSString stringWithFormat:@"Insulation startup5 diagnostic root resolution failed\nentry %@\ncurrent %@\nexecutable rc=%d raw=%s resolved=%s errno=%d (%s)\nFixed target was not opened.\n",initial,INHelperIdentity(),rc,rc ? "unavailable" : raw,resolved ? actual : "unavailable",e,strerror(e)];
    }
    if(diagnostic) { NSString *text=root ? INHelperDiagnose(root,initial)[@"message"] : rootFailure; fputs(text.UTF8String,stdout); return root ? 0 : 78; }
    NSMutableData *input = [NSMutableData data]; uint8_t buffer[8192]; ssize_t n;
    while ((n=read(STDIN_FILENO,buffer,sizeof(buffer)))>0) { if(input.length+(NSUInteger)n>12*1024*1024) return 65; [input appendBytes:buffer length:(NSUInteger)n]; }
    if(n<0) return 74;
    id request = [NSPropertyListSerialization propertyListWithData:input options:0 format:NULL error:NULL];
    NSDictionary *response = !root ? @{@"ok":@NO,@"message":rootFailure} : ([request isKindOfClass:NSDictionary.class] && [request isEqual:@{@"operation":@"diagnose"}] ? INHelperDiagnose(root,initial) : INHelperHandle(request,root));
    NSData *output = [NSPropertyListSerialization dataWithPropertyList:response format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    const uint8_t *bytes=output.bytes; NSUInteger offset=0;
    while(offset<output.length) { n=write(STDOUT_FILENO,bytes+offset,output.length-offset); if(n<=0) return 74; offset+=(NSUInteger)n; }
    return [response[@"ok"] boolValue] ? 0 : 1;
} }

#endif
