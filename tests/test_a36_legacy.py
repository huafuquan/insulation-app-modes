from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
legacy=(R/'tests/LegacyUnifiedStore79.h').read_text()
for n in ['INStoreTransaction','INStoreRead','INStoreDisk','INStorePath']:
 legacy=legacy.replace(n,'Legacy'+n)
head='''#import <Foundation/Foundation.h>
#import "ManualIntent.h"
#include <assert.h>
#include <sys/wait.h>
'''
body=r'''
int main(int argc,const char **argv){@autoreleasepool{
 if(argc==3){NSString *dir=@(argv[2]);for(int i=0;i<100;i++)assert(LegacyINStoreTransaction(dir,^(NSMutableDictionary *d){d[[NSString stringWithFormat:@"helper-%d",i]]=@(i);}));assert(LegacyINStoreRead(dir));return 0;}
 NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];NSFileManager *fm=NSFileManager.defaultManager;assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
 assert(INStoreTransaction(dir,^(NSMutableDictionary *d){d[@"unknown"]=@42;}));
 pid_t child=fork();assert(child>=0);if(!child){execl(argv[0],argv[0],"helper",dir.fileSystemRepresentation,NULL);_exit(127);}
 for(int i=0;i<100;i++)assert(INStoreTransaction(dir,^(NSMutableDictionary *d){d[[NSString stringWithFormat:@"a36-%d",i]]=@(i);}));
 int status;assert(waitpid(child,&status,0)>0&&WIFEXITED(status)&&WEXITSTATUS(status)==0);
 NSDictionary *d=INStoreRead(dir);assert([d[@"unknown"] isEqual:@42]);for(int i=0;i<100;i++){assert(([d[[NSString stringWithFormat:@"helper-%d",i]] isEqual:@(i)]));assert(([d[[NSString stringWithFormat:@"a36-%d",i]] isEqual:@(i)]));}
 assert(INManualWrite(dir,@"fullPower",@"arc"));assert([LegacyINStoreRead(dir)[@"manualIntentV1"][@"mode"] isEqual:@"fullPower"]);
 assert(LegacyINStoreTransaction(dir,^(NSMutableDictionary *d){NSMutableDictionary *v=[d[@"manualIntentV1"] mutableCopy];v[@"revision"]=@"old-helper-revision";v[@"mode"]=@"off";d[@"manualIntentV1"]=v;}));assert([INManualRead(dir)[@"revision"] isEqual:@"old-helper-revision"]);
 [fm removeItemAtPath:dir error:NULL];puts("PASS exact d79 legacy store + a36 independent processes: 200 fields retained; protocol31/manual revision bidirectional compatibility; no Helper package modified");
}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.mm';p.write_text(head+legacy+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-I'+str(R/'addon'),'-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
