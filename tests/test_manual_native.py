from pathlib import Path
import sys,subprocess,tempfile
r=Path(__file__).resolve().parents[1]
if sys.platform!='darwin':
 print('SKIP Foundation host execution outside macOS');sys.exit()
s=r'''#import <Foundation/Foundation.h>
#import "ManualIntent.h"
#include <assert.h>
int main(){@autoreleasepool{
 NSString *d=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 assert([[NSFileManager defaultManager] createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:nil]);
 NSString *p=INManualPath(d);
 assert(!INManualRead(d)); assert(!INManualWrite(d,@"bad",@"arc"));
 assert(INManualWrite(d,@"lowPower",@"arc"));
 assert([INManualRead(d)[@"mode"] isEqual:@"lowPower"]);
 NSMutableDictionary *m=[INManualRead(d) mutableCopy];m[@"unrelated"]=@[@1,@2];[m writeToFile:p atomically:YES];
 assert(INManualWrite(d,@"fullPower",@"home"));
 assert(([INManualRead(d)[@"unrelated"] isEqual:@[@1,@2]]));
 assert(INManualWrite(d,@"off",@"original-cc"));
 assert([INManualRead(d)[@"mode"] isEqual:@"off"]);
 [@"corrupt" writeToFile:p atomically:YES encoding:NSUTF8StringEncoding error:nil];
 assert(!INManualRead(d));assert(!INManualWrite(d,@"lowPower",@"arc"));
 assert(!INManualWrite([d stringByAppendingPathComponent:@"missing"],@"lowPower",@"arc"));
 [[NSFileManager defaultManager] removeItemAtPath:d error:nil];
}}
'''
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'test.m';p.write_text(s)
 subprocess.run(['xcrun','clang','-fobjc-arc','-framework','Foundation','-I'+str(r/'addon'),str(p),'-o',t+'/run'],check=True)
 subprocess.run([t+'/run'],check=True)
print('PASS exact production protocol Foundation writes, version/mode/readback, fresh merge unrelated keys, malformed and missing-directory failures, independent of companion install')
