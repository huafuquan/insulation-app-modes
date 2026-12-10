#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#import <dlfcn.h>

// Resolve on every explicit refresh. Never cache a randomized root or scan old roots.
static NSString *INStartupDisabledPath(NSString **message) {
    // Vendor InsulationPrefs imports __Z6jbrootP8NSString (Mach-O spelling).
    // Its ARM64 call passes an NSString in x0 and retains the object return.
    NSString *(*map)(NSString *) = (NSString *(*)(NSString *))dlsym(RTLD_DEFAULT, "_Z6jbrootP8NSString");
    NSString *root = map ? map(@"/") : nil;
    if (![root isKindOfClass:NSString.class] || !root.isAbsolutePath || [root isEqual:@"/"]) {
        if (message) *message = @"无法通过当前 RootHide 路径 API 确认 jbroot；未读取其他目录。";
        return nil;
    }
    root = root.stringByStandardizingPath;
    if ([root isEqual:@"/"]) { if (message) *message = @"RootHide 返回无效根路径。"; return nil; }
    return [root stringByAppendingPathComponent:@"mnt/var/db/com.apple.xpc.launchd/disabled.plist"];
}
static NSArray<NSString *> *INStartupParse(NSData *data, NSString **message, NSUInteger *falseCount) {
    if (falseCount) *falseCount = 0;
    if (!data || data.length > 8 * 1024 * 1024) { if (message) *message = @"文件无法读取或超过 8 MiB 预览限制。"; return nil; }
    NSError *error = nil;
    id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:&error];
    if (![plist isKindOfClass:NSDictionary.class]) { if (message) *message = @"格式错误：需要 label → 布尔值的 plist 字典。"; return nil; }
    NSMutableArray *labels = [NSMutableArray array];
    for (id key in plist) {
        id value = plist[key];
        if (![key isKindOfClass:NSString.class] || ![key length] || CFGetTypeID((__bridge CFTypeRef)value) != CFBooleanGetTypeID()) {
            if (message) *message = @"格式错误：每个 label 必须非空，值必须为 true/false；未展示不完整结果。";
            return nil;
        }
        if ([value boolValue]) [labels addObject:key]; else if (falseCount) (*falseCount)++;
    }
    return [labels sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
