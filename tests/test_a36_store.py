"""Execute exact production store bodies on macOS; instrumentation only at I/O/notify boundary."""
from pathlib import Path
import subprocess,tempfile,json,os
R=Path(__file__).resolve().parents[1]
store=(R/'addon/UnifiedStore.h').read_text()
manual=(R/'addon/ManualIntent.h').read_text().replace('#import "UnifiedStore.h"','').replace('#import <notify.h>','')
custom=(R/'addon/CustomCPUPreferences.h').read_text(); update=custom[custom.index('static inline BOOL INCustomCPUUpdate'):]
head=r'''#import <Foundation/Foundation.h>
#include <assert.h>
#include <sys/file.h>
#include <sys/wait.h>
#include <unistd.h>
static int writes,reads,locks,posts;
@interface NSDictionary (CountedWrite)
-(BOOL)countedWrite:(NSString *)path atomically:(BOOL)atomic;
@end
@implementation NSDictionary (CountedWrite)
-(BOOL)countedWrite:(NSString *)path atomically:(BOOL)atomic {writes++;return [self writeToFile:path atomically:atomic];}
@end
@interface NSData (CountedRead)
+(instancetype)countedRead:(NSString *)path;
@end
@implementation NSData (CountedRead)
+(instancetype)countedRead:(NSString *)path {reads++;return [self dataWithContentsOfFile:path];}
@end
static int countedFlock(int fd,int op){if(op==LOCK_EX)locks++;return flock(fd,op);}
static int countedNotify(const char *name){(void)name;posts++;return 0;}
#define writeToFile countedWrite
#define dataWithContentsOfFile countedRead
#define flock countedFlock
#define notify_post countedNotify
'''
body=r'''
#undef writeToFile
#undef dataWithContentsOfFile
#undef flock
static NSString *dir;
static NSString *INCustomCPUPlistPath(void){return INStorePath(dir);}
static const char *INCustomCPUNotification="test.changed";
UPDATE
static void zero(){writes=reads=locks=posts=0;}
int main(int argc,const char **argv){@autoreleasepool{
 if(argc==4 && !strcmp(argv[1],"worker")){
  dir=@(argv[2]);NSString *role=@(argv[3]);
  for(int i=0;i<100;i++)assert(INStoreTransaction(dir,^(NSMutableDictionary *d){d[[role stringByAppendingFormat:@"-%d",i]]=@(i);}));return 0;
 }
 dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 NSFileManager *fm=NSFileManager.defaultManager;assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
 assert(([@{@"insulationHelperStoreProtocol":@31,@"unknown":@{@"future":@7},@"value":@1} writeToFile:INStorePath(dir) atomically:YES]));
 zero();for(int i=0;i<1000;i++){NSDictionary *d=INStoreRead(dir);assert([d[@"value"] isEqual:@1]);assert(![d isKindOfClass:NSMutableDictionary.class]);}
 assert(writes==0&&reads==1000&&locks==0&&posts==0);puts("PASS migrated reads=1000 writes=0 replacements=0 exclusiveLocks=0");
 zero();assert(INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"value"]=@1;}));assert(writes==0&&reads==1&&locks==1&&posts==0);puts("PASS same-value success reads=1 writes=0 notifications=0");
 zero();assert(INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"value"]=@2;}));assert(writes==1&&reads==2&&locks==1&&posts==1);puts("PASS mutation reads=2 writes=1 notifications=1");
 assert(INManualWrite(dir,@"off",@"test"));NSString *rev=INManualRead(dir)[@"revision"];assert(INManualWrite(dir,@"off",@"test"));assert(![rev isEqual:INManualRead(dir)[@"revision"]]);puts("PASS repeated explicit manual action creates new revision");
 // Independent processes exercise UI, Observer and ARC disjoint fresh merges.
 pid_t children[3];const char *roles[]={"UI","Observer","ARC"};
 for(int i=0;i<3;i++){children[i]=fork();assert(children[i]>=0);if(!children[i]){execl(argv[0],argv[0],"worker",dir.fileSystemRepresentation,roles[i],NULL);_exit(127);}}
 for(int i=0;i<3;i++){int status;assert(waitpid(children[i],&status,0)>0&&WIFEXITED(status)&&WEXITSTATUS(status)==0);}
 NSDictionary *all=INStoreRead(dir);for(int r=0;r<3;r++)for(int i=0;i<100;i++)assert(([all[[@(roles[r]) stringByAppendingFormat:@"-%d",i]] isEqual:@(i)]));assert([all[@"unknown"] isEqual:@{@"future":@7}]);puts("PASS independent UI/Observer/ARC processes: 300 fields retained + unknown");
 [fm removeItemAtPath:INStorePath(dir) error:NULL];NSString *legacy=[dir stringByAppendingPathComponent:@"com.doimty.insulation-customcpu.plist"];
 assert(([@{@"legacy":@42,@"unknown":@{@"old":@1}} writeToFile:legacy atomically:YES]));zero();all=INStoreRead(dir);assert([all[@"legacy"] isEqual:@42]&&[all[@"insulationHelperStoreProtocol"] isEqual:@31]);assert(writes==1&&[fm fileExistsAtPath:legacy]);zero();assert(INStoreRead(dir)&&writes==0&&locks==0);puts("PASS first migration writes once, repeated migration pure read, legacy retained");
 [@"broken" writeToFile:INStorePath(dir) atomically:YES encoding:NSUTF8StringEncoding error:NULL];NSData *bad=[NSData dataWithContentsOfFile:INStorePath(dir)];zero();assert(!INStoreRead(dir));assert(!INCustomCPUUpdate(^(NSMutableDictionary *d){d[@"x"]=@1;}));assert(writes==0&&posts==0&&[bad isEqual:[NSData dataWithContentsOfFile:INStorePath(dir)]]);puts("PASS corrupt final protected; read/write failure no notification");
 [fm removeItemAtPath:INStorePath(dir) error:NULL];[@"broken legacy" writeToFile:legacy atomically:YES encoding:NSUTF8StringEncoding error:NULL];zero();all=INStoreRead(dir);assert(!all[@"insulationHelperStoreProtocol"]&&writes==0);assert([fm fileExistsAtPath:legacy]);puts("PASS corrupt legacy retained, migration not falsely completed");
 [fm removeItemAtPath:legacy error:NULL];[fm createDirectoryAtPath:INStorePath(dir) withIntermediateDirectories:NO attributes:nil error:NULL];zero();assert(!INStoreRead(dir)&&writes==0);assert(!INStoreTransaction(@"/no/such/directory",^(NSMutableDictionary *d){d[@"x"]=@1;}));puts("PASS directory/unopenable path fail safe");
 [fm removeItemAtPath:dir error:NULL];
}}
'''.replace('UPDATE',update)
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'store.mm';p.write_text(head+store+manual+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-I'+str(R/'addon'),'-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
