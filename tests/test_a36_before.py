from pathlib import Path
import subprocess,tempfile
R=Path(__file__).resolve().parents[1]
t=(R/'tests/test_a36_store.py').read_text();head=t.split("head=r'''",1)[1].split("'''",1)[0]
store=(R/'tests/LegacyUnifiedStore79.h').read_text()
body=r'''
#undef writeToFile
#undef dataWithContentsOfFile
#undef flock
int main(){@autoreleasepool{
 NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];NSFileManager *fm=NSFileManager.defaultManager;assert([fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
 assert(([@{@"insulationHelperStoreProtocol":@31,@"unknown":@7} writeToFile:INStorePath(dir) atomically:YES]));
 writes=reads=locks=posts=0;
 for(int i=0;i<1000;i++)assert(INStoreRead(dir));assert(writes==1000&&reads==3000&&locks==1000&&posts==0);
 printf("BASELINE migrated reads1000: fileReads=%d writes=%d exclusiveLocks=%d notifications=%d\n",reads,writes,locks,posts);
 [fm removeItemAtPath:dir error:NULL];
}}
'''
with tempfile.TemporaryDirectory() as d:
 p=Path(d)/'t.mm';p.write_text(head+store+body)
 subprocess.run(['xcrun','clang++','-std=c++17','-fobjc-arc','-fblocks','-framework','Foundation',str(p),'-o',d+'/run'],check=True)
 subprocess.run([d+'/run'],check=True)
