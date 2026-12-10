#import <Foundation/Foundation.h>
#import <sys/mount.h>
// A containing volume or a path component named mnt is not proof of a file mount.
static NSString *INStartupMountEvidence(NSString *path) {
    if (!path.length) return @"挂载状态未知";
    struct statfs *mounts = NULL;
    int count = getmntinfo(&mounts, MNT_NOWAIT);
    if (count <= 0 || !mounts) return @"挂载状态未知";
    NSString *target = path.stringByStandardizingPath;
    for (int i = 0; i < count; i++) {
        NSString *destination = [NSString stringWithUTF8String:mounts[i].f_mntonname];
        NSString *source = [NSString stringWithUTF8String:mounts[i].f_mntfromname];
        // Accept only explicit exact target mapping with a distinct, absolute source.
        // Parent/root disk mounts are deliberately insufficient evidence.
        if ([destination.stringByStandardizingPath isEqual:target] && source.isAbsolutePath && ![source.stringByStandardizingPath isEqual:target]) return @"当前已挂载";
    }
    // iOS APIs may omit file redirections from their visible mount table.
    // No exact entry is not reliable proof of absence in this environment.
    return @"挂载状态未知";
}
