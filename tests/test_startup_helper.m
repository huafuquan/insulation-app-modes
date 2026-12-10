#define IN_STARTUP_HELPER_TEST 1
#import "../addon/StartupHelper.m"
#include <assert.h>
int main(void) { @autoreleasepool {
    NSData *expected=[NSPropertyListSerialization dataWithPropertyList:@{@"com.test":@YES,@"preserve":@"opaque"} format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    NSDictionary *base=@{@"expected":expected,@"updates":@{},@"removals":@[],@"device":@0,@"inode":@0};
    NSMutableDictionary *r=[base mutableCopy];
    r[@"path"]=@"/etc/passwd"; assert(![INHelperHandle(r,@"/nonexistent")[@"ok"] boolValue]);
    r=[base mutableCopy];r[@"updates"]=@{@"com.test":@"not bool"};assert([INHelperHandle(r,@"/nonexistent")[@"message"] isEqual:@"值必须为布尔值"]);
    r=[base mutableCopy];r[@"updates"]=@{@"preserve":@YES};assert([INHelperHandle(r,@"/nonexistent")[@"message"] isEqual:@"拒绝编辑非布尔键"]);
    r=[base mutableCopy];r[@"removals"]=@[@"preserve"];assert([INHelperHandle(r,@"/nonexistent")[@"message"] isEqual:@"拒绝编辑非布尔键"]);
    r=[base mutableCopy];r[@"updates"]=@{@"has space":@YES};assert([INHelperHandle(r,@"/nonexistent")[@"message"] isEqual:@"label 无效"]);
    assert(![INHelperHandle(@{},@"/nonexistent")[@"ok"] boolValue]);
    r=[base mutableCopy];r[@"updates"]=@{@"com.test":@NO}; assert([INHelperHandle(r,@"/nonexistent")[@"message"] containsString:@"父目录"]);
    puts("PASS production helper validator: arbitrary path, nonbool edit/delete, malformed labels/schema, unavailable target rejected");
} return 0; }
