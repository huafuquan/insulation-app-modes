// Offline operator utility, never installed or automatically executed.
// Requires both packages installed AND all old injected processes terminated.
#import <Foundation/Foundation.h>
#import "UnifiedStore.h"
#include <assert.h>
int main(int argc,char **argv){@autoreleasepool{
 if(argc!=3 || strcmp(argv[2],"--paired-a31-d79-reloaded-no-old-writers")){fprintf(stderr,"usage: cleanup PreferencesDirectory --paired-a31-d79-reloaded-no-old-writers\nRefuses implicit device operations; operator must verify no a30/d78 writer exists.\n");return 64;}
 NSString *dir=@(argv[1]);
 if(!INStoreTransaction(dir,^(NSMutableDictionary *d){(void)d;}))return 1;
 int fd=open(dir.fileSystemRepresentation,O_RDONLY);if(fd<0)return 1;if(flock(fd,LOCK_EX)){close(fd);return 1;}
 int rc=0;BOOL good;NSDictionary *d=INStoreDisk(INStorePath(dir),&good);
 NSArray *names=@[@"com.doimty.insulation-customcpu.plist",@"com.doimty.insulation-appmode6-state.plist",@"com.doimty.insulation-battery-cycle-v1.plist",@"com.doimty.insulation-manual-intent-v1.plist"];
 if(!good || ![d[@"insulationHelperStoreProtocol"] isEqual:@31])rc=1;
 // Validate every legacy file before deleting any. Damaged sources stay intact.
 for(NSString *name in names){BOOL valid;INStoreDisk([dir stringByAppendingPathComponent:name],&valid);if(!valid)rc=1;}
 if(!rc){for(NSString *name in names){NSString *p=[dir stringByAppendingPathComponent:name];if([[NSFileManager defaultManager] fileExistsAtPath:p] && ![[NSFileManager defaultManager] removeItemAtPath:p error:NULL])rc=1;}
 NSString *lock=[dir stringByAppendingPathComponent:@"com.doimty.insulation-manual-intent-v1.plist.lock"];
 if([[NSFileManager defaultManager] fileExistsAtPath:lock] && ![[NSFileManager defaultManager] removeItemAtPath:lock error:NULL])rc=1;}
 flock(fd,LOCK_UN);close(fd);return rc;
}}
