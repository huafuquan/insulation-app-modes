#import <Foundation/Foundation.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>
#include <fcntl.h>
static BOOL INStartupHelperExchange(NSString *helper, NSData *request, NSString **message) {
    struct stat st;
    if(lstat(helper.fileSystemRepresentation,&st) || !S_ISREG(st.st_mode) || st.st_uid!=0 || (st.st_mode & 07777)!=04755) { if(message)*message=@"受限保存 helper 未安装为 root:4755；未保存。请核对测试包安装/RootHide 签名注册。"; return NO; }
    // Anonymous regular descriptors avoid pipe-capacity deadlocks for bounded 8 MiB snapshots.
    char inTemplate[PATH_MAX], outTemplate[PATH_MAX];
    snprintf(inTemplate,sizeof(inTemplate),"%s/insulation-in-XXXXXX",NSTemporaryDirectory().fileSystemRepresentation);
    snprintf(outTemplate,sizeof(outTemplate),"%s/insulation-out-XXXXXX",NSTemporaryDirectory().fileSystemRepresentation);
    int input=mkstemp(inTemplate), output=mkstemp(outTemplate); if(input>=0)unlink(inTemplate); if(output>=0)unlink(outTemplate);
    BOOL ok=NO; pid_t pid=0; int status=0; int rc=0;
    posix_spawn_file_actions_t actions;
    char *argv[]={(char *)helper.fileSystemRepresentation,NULL}; char *env[]={"PATH=/usr/bin:/bin","HOME=/var/root",NULL};
    if(input<0 || output<0 || !request || !INStartupWriteBytes(input,request.bytes,request.length) || lseek(input,0,SEEK_SET)<0) { if(message)*message=@"保存通信准备失败；未提交"; goto cleanup; }
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions,input,STDIN_FILENO); posix_spawn_file_actions_adddup2(&actions,output,STDOUT_FILENO);
    posix_spawn_file_actions_addopen(&actions,STDERR_FILENO,"/dev/null",O_WRONLY,0);
    posix_spawn_file_actions_addclose(&actions,input); posix_spawn_file_actions_addclose(&actions,output);
    rc=posix_spawn(&pid,helper.fileSystemRepresentation,&actions,NULL,argv,env); posix_spawn_file_actions_destroy(&actions);
    if(rc) { if(message)*message=[NSString stringWithFormat:@"受限 helper 启动失败：%s（%d）；未提交。RootHide 安装签名/权限注册尚待核对。",strerror(rc),rc]; goto cleanup; }
    while(waitpid(pid,&status,0)<0) { if(errno==EINTR)continue; if(message)*message=@"helper 结果不可确认；请刷新核对目标与备份"; goto cleanup; }
    {
        struct stat outStat; NSData *responseData=nil;
        if(!fstat(output,&outStat) && outStat.st_size>0 && outStat.st_size<65536) responseData=INStartupReadFD(output);
        id response=responseData ? [NSPropertyListSerialization propertyListWithData:responseData options:0 format:NULL error:NULL] : nil;
        ok=WIFEXITED(status) && WEXITSTATUS(status)==0 && [response isKindOfClass:NSDictionary.class] && [response[@"ok"] boolValue];
        if(message)*message=[response isKindOfClass:NSDictionary.class] ? response[@"message"] : @"helper 未返回有效结果；可能未获得 root/RootHide 注册未生效。结果未确认，请刷新核对。";
    }
cleanup:
    if(input>=0)close(input); if(output>=0)close(output); return ok;
}
static BOOL INStartupPrivilegedSave(NSString *path, NSData *expected, NSDictionary *records, unsigned long long device, unsigned long long inode, NSString **message) {
    NSString *resolved = INStartupDisabledPath(NULL);
    NSString *suffix = @"/mnt/var/db/com.apple.xpc.launchd/disabled.plist";
    if (![resolved isEqual:path] || ![path hasSuffix:suffix]) { if(message)*message=@"当前 jbroot 已变化，未提交"; return NO; }
    NSDictionary *before = [NSPropertyListSerialization propertyListWithData:expected options:0 format:NULL error:NULL];
    NSMutableDictionary *updates=[NSMutableDictionary dictionary]; NSMutableArray *removals=[NSMutableArray array];
    for(NSString *key in records) if(![records[key] isEqual:before[key]]) updates[key]=records[key];
    for(NSString *key in before) if(!records[key]) [removals addObject:key];
    NSData *request=[NSPropertyListSerialization dataWithPropertyList:@{@"expected":expected,@"updates":updates,@"removals":removals,@"device":@(device),@"inode":@(inode)} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    NSString *root=[path substringToIndex:path.length-suffix.length]; NSString *helper=[root stringByAppendingPathComponent:@"usr/libexec/insulation-startup-save"];
    BOOL ok=INStartupHelperExchange(helper,request,message);
        if(ok) {
            struct stat current; NSData *actual=[NSData dataWithContentsOfFile:path];
            id plist=actual ? [NSPropertyListSerialization propertyListWithData:actual options:0 format:NULL error:NULL] : nil;
            ok=stat(path.fileSystemRepresentation,&current)==0 && current.st_dev==device && current.st_ino==inode && [plist isEqual:records];
            if(!ok && message)*message=@"helper 已返回，但客户端回读/身份不一致；保存结果未确认，请停止编辑并核对备份。";
        }
    return ok;
}
static NSString *INStartupDiagnostic(void) {
    NSString *message=nil, *path=INStartupDisabledPath(&message);
    NSString *suffix=@"/mnt/var/db/com.apple.xpc.launchd/disabled.plist";
    if(![path hasSuffix:suffix])return message ?: @"固定路径解析失败";
    NSString *helper=[[path substringToIndex:path.length-suffix.length] stringByAppendingPathComponent:@"usr/libexec/insulation-startup-save"];
    NSData *request=[NSPropertyListSerialization dataWithPropertyList:@{@"operation":@"diagnose"} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    INStartupHelperExchange(helper,request,&message);
    return [NSString stringWithFormat:@"Preferences resolved=%@\n%@",path,message ?: @"helper 无结果"];
}
