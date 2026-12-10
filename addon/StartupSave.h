#import <Foundation/Foundation.h>
#include "StartupFileIO.h"
#include <sys/mount.h>

// Never rename/unlink the target: it may be a file-level mount.
static NSData *INStartupReadFD(int fd) {
    struct stat st; if (fstat(fd, &st) || st.st_size < 0 || st.st_size > 8*1024*1024) return nil;
    NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)st.st_size];
    return INStartupReadBytes(fd, data.mutableBytes, data.length) ? data : nil;
}

#ifndef IN_STARTUP_CLIENT
static BOOL INStartupWriteFD(int fd, NSData *data) {
    return INStartupWriteBytes(fd, data.bytes, data.length);
}
static BOOL INStartupSave(NSString *path, NSData *expected, NSDictionary *records, unsigned long long device, unsigned long long inode, NSString **message) {
    NSError *error = nil; NSPropertyListFormat format = NSPropertyListXMLFormat_v1_0;
    [NSPropertyListSerialization propertyListWithData:expected options:0 format:&format error:NULL];
    NSData *next = [NSPropertyListSerialization dataWithPropertyList:records format:format options:0 error:&error];
    if (!next || next.length > 8*1024*1024) { if (message) *message = error.localizedDescription ?: @"保存内容超过限制"; return NO; }
    // Check the selected source itself, never infer its flags from the system mirror.
    // Do not retry a different namespace or remount when this view is read-only.
    struct statfs selectedFS;
    if (statfs(path.fileSystemRepresentation, &selectedFS) == 0 && (selectedFS.f_flags & MNT_RDONLY)) {
        if (message) *message = @"所选源文件所在挂载视图为只读；未尝试读写打开或写入。系统 bindfs 镜像与 jbroot 源视图可能不同，不自动切换路径或修改挂载。";
        return NO;
    }
    int fd = open(path.fileSystemRepresentation, O_RDWR | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) {
        int openError = errno;
        NSString *reason = openError == EROFS ? @"当前所选视图只读" :
            openError == EPERM ? @"进程环境拒绝写入；仅凭 EPERM 不能确定具体保护原因" :
            openError == EACCES ? @"访问被拒绝；不自动改变权限" : @"打开失败";
        if (message) *message = [NSString stringWithFormat:@"受限保存入口 open 失败：%s（errno %d）。%@。未写目标；不切换到系统镜像、不重试其他保存链。", strerror(openError), openError, reason];
        return NO;
    }
    BOOL result = NO; BOOL locked = flock(fd, LOCK_EX | LOCK_NB) == 0;
    struct stat initial, current;
    if (!locked || fstat(fd, &initial) || !S_ISREG(initial.st_mode) || initial.st_dev != device || initial.st_ino != inode || stat(path.fileSystemRepresentation, &current) || initial.st_dev != current.st_dev || initial.st_ino != current.st_ino || ![INStartupReadFD(fd) isEqual:expected]) {
        if (message) *message = @"目标被锁定、不是普通文件或已并发变化；未写入。";
    } else {
        NSString *base = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
        NSString *directory = [[base stringByAppendingPathComponent:@"Insulation/StartupBackups"] stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        BOOL backed = [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:&error];
        NSString *backup = [directory stringByAppendingPathComponent:@"disabled.plist"];
        NSDictionary *metadata = @{ @"path":path, @"uid":@(initial.st_uid), @"gid":@(initial.st_gid), @"mode":@(initial.st_mode & 07777), @"inode":@(initial.st_ino), @"device":@(initial.st_dev) };
        backed = backed && [expected writeToFile:backup options:NSDataWritingAtomic error:&error] && [metadata writeToFile:[directory stringByAppendingPathComponent:@"metadata.plist"] atomically:YES] && [[NSData dataWithContentsOfFile:backup] isEqual:expected];
        if (!backed) { if (message) *message = error.localizedDescription ?: @"备份失败；未写目标。"; }
        else if (stat(path.fileSystemRepresentation, &current) || current.st_ino != initial.st_ino || current.st_dev != initial.st_dev || ![INStartupReadFD(fd) isEqual:expected]) { if (message) *message = @"备份期间目标变化；未写入。"; }
        else {
            BOOL wrote = INStartupWriteFD(fd, next);
            NSData *readback = INStartupReadFD(fd);
            BOOL metadataOK = fstat(fd, &current) == 0 && current.st_uid == initial.st_uid && current.st_gid == initial.st_gid && (current.st_mode & 07777) == (initial.st_mode & 07777);
            struct stat named; BOOL samePath = stat(path.fileSystemRepresentation, &named) == 0 && named.st_ino == initial.st_ino && named.st_dev == initial.st_dev;
            result = wrote && [readback isEqual:next] && metadataOK && samePath;
            if (message) *message = result ? [NSString stringWithFormat:@"已保存并回读验证。备份：%@。仅更新配置，不执行 launchctl，不保证进程立即变化。", backup] : [NSString stringWithFormat:@"保存或回读/元数据验证失败，目标可能已部分修改；未宣称成功。停止后续编辑并核对目标，原内容备份：%@。", backup];
            // Do not blindly roll back: an uncooperative external writer may have modified it.
        }
    }
    if (locked) flock(fd, LOCK_UN); close(fd); return result;
}

#endif
