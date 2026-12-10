#import <Foundation/Foundation.h>
#include <sys/mount.h>
#include <assert.h>
static int statCalls;
static int fixtureStatFS(const char *path, struct statfs *value) {
    assert(strcmp(path,"/fixture/disabled.plist")==0);
    memset(value,0,sizeof(*value)); value->f_flags=MNT_RDONLY; statCalls++;
    return 0;
}
#define statfs(...) fixtureStatFS(__VA_ARGS__)
#import "../addon/StartupSave.h"
#undef statfs
int main(void) { @autoreleasepool {
    NSData *old=[NSPropertyListSerialization dataWithPropertyList:@{@"com.test":@YES} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    NSString *message=nil;
    assert(!INStartupSave(@"/fixture/disabled.plist",old,@{@"com.test":@NO},0,0,&message));
    assert(statCalls==1);
    assert([message containsString:@"只读"]);
    assert([message containsString:@"未尝试读写打开"]);
    puts("PASS production source-view read-only preflight: mocked statfs, nonexistent fixture, no open or write, no alternate namespace retry");
} return 0; }
