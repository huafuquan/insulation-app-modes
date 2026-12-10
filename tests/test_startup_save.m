#import <Foundation/Foundation.h>
#import "../addon/StartupSave.h"
#include <assert.h>
static NSData *encode(NSDictionary *d, NSPropertyListFormat f) { return [NSPropertyListSerialization dataWithPropertyList:d format:f options:0 error:NULL]; }
int main(void) { @autoreleasepool {
 NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 assert([NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
 NSString *p=[dir stringByAppendingPathComponent:@"disabled.plist"]; NSString *msg=nil;
 for (NSNumber *f in @[@(NSPropertyListXMLFormat_v1_0),@(NSPropertyListBinaryFormat_v1_0)]) {
  NSDictionary *initial=@{@"keep":@"nonbool",@"delete":@YES,@"enable":@YES};
  NSData *old=encode(initial,f.unsignedIntegerValue); assert([old writeToFile:p atomically:YES]); chmod(p.fileSystemRepresentation,0640);
  struct stat st,now; assert(stat(p.fileSystemRepresentation,&st)==0);
  int observer=open(p.fileSystemRepresentation,O_RDONLY); assert(observer>=0);
  NSDictionary *next=@{@"keep":@"nonbool",@"enable":@NO,@"disable":@YES,@"added":@NO};
  assert(INStartupSave(p,old,next,st.st_dev,st.st_ino,&msg));
  NSData *bytes=INStartupReadFD(observer); NSPropertyListFormat actual=0;
  NSDictionary *read=[NSPropertyListSerialization propertyListWithData:bytes options:0 format:&actual error:NULL];
  assert([read isEqual:next] && actual==f.unsignedIntegerValue); assert(stat(p.fileSystemRepresentation,&now)==0);
  assert(st.st_ino==now.st_ino && st.st_dev==now.st_dev && st.st_uid==now.st_uid && st.st_gid==now.st_gid && (now.st_mode&07777)==0640);
  assert(!INStartupSave(p,old,initial,st.st_dev,st.st_ino,&msg)); // stale bytes
  assert(!INStartupSave(p,bytes,initial,st.st_dev,st.st_ino+1,&msg));
  int lock=open(p.fileSystemRepresentation,O_RDWR); assert(flock(lock,LOCK_EX|LOCK_NB)==0);
  assert(!INStartupSave(p,bytes,initial,st.st_dev,st.st_ino,&msg)); close(lock);
  NSString *link=[dir stringByAppendingPathComponent:@"symlink"]; unlink(link.fileSystemRepresentation); assert(symlink(p.fileSystemRepresentation,link.fileSystemRepresentation)==0);
  assert(!INStartupSave(link,bytes,initial,st.st_dev,st.st_ino,&msg)); close(observer);
 }
 [NSFileManager.defaultManager removeItemAtPath:dir error:NULL];
 puts("PASS production Foundation save: XML/binary format, add/delete/false/true/merge, unknown-value preservation, original FD readback, inode/mode/owner, stale/inode/lock/symlink rejection; backups verified by production function");
} return 0; }
