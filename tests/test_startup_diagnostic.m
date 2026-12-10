#define IN_STARTUP_HELPER_TEST 1
#import "../addon/StartupHelper.m"
#include <assert.h>
int main(void) { @autoreleasepool {
 NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 NSString *path=INHelperTarget(root);
 assert([NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL]);
 NSData *before=[@"diagnostic fixture, must stay identical" dataUsingEncoding:NSUTF8StringEncoding];
 assert([before writeToFile:path atomically:NO]);
 struct stat a,b; assert(!stat(path.fileSystemRepresentation,&a));
 NSString *text=INHelperDiagnose(root,INHelperIdentity())[@"message"];
 assert([text containsString:@"O_RDONLY|O_NOFOLLOW|O_CLOEXEC"]);
 assert([text containsString:@"O_RDWR|O_NOFOLLOW|O_CLOEXEC"]);
 for (NSString *label in @[@"open O_RDWR flags=", @"open O_RDWR|O_NOFOLLOW flags=", @"open O_RDWR|O_CLOEXEC flags="]) assert([text containsString:label]);
 assert([text containsString:@"flags=0x"] && [text containsString:@"realpath="] && [text containsString:@"production-parent"]);
 assert(!stat(path.fileSystemRepresentation,&b));
 assert(a.st_dev==b.st_dev && a.st_ino==b.st_ino && a.st_size==b.st_size && a.st_mtime==b.st_mtime && a.st_flags==b.st_flags && a.st_mode==b.st_mode);
 assert([[NSData dataWithContentsOfFile:path] isEqual:before]);
 assert([NSFileManager.defaultManager removeItemAtPath:root error:NULL]);
 text=INHelperDiagnose(root,INHelperIdentity())[@"message"];
 assert([text containsString:@"fd=-1 errno=2"]);
 assert(![NSFileManager.defaultManager fileExistsAtPath:path]);
 puts("PASS production diagnostic: existing fixture bytes/metadata unchanged; missing fixed target not created; failures retain errno");
 } return 0; }
