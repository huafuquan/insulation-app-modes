#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <notify.h>

// Shared by UI and runtime. Modes deliberately match original InsulationModeValues.
// Missing bundle identifier = follow original global mode; enable flag does not erase modes.
static NSString * const INCustomCPUEnabledKey = @"customCPUEnabled";
static NSString * const INCustomCPUModesKey = @"customCPUModes";
static const char * const INCustomCPUNotification = "com.doimty.insulation.customcpu.changed";
// Optional diagnostic branch output; preserves appmode2 resolution semantics exactly.
static inline NSString *INCustomCPUPlistPathDetail(NSString **branch) {
    NSString *(*original)(void) = (NSString *(*)(void))dlsym(RTLD_DEFAULT, "InsulationPrefsPlistPath");
    NSString *path = original ? original() : nil;
    if (branch) *branch=@"original";
    if (![path isKindOfClass:NSString.class] || !path.length) {
        path = @"/var/mobile/Library/Preferences/com.doimty.insulation-prefs.plist";
        // Original function calls jbroot(NSString *); preserve that mapping when available.
        NSString *(*map)(NSString *) = (NSString *(*)(NSString *))dlsym(RTLD_DEFAULT, "_Z6jbrootP8NSString");
        NSString *mapped = map ? map(path) : nil;
        if (mapped.length) { path = mapped; if (branch) *branch=@"mapped"; }
        else if (branch) *branch=@"raw-fallback";
    }
    // Separate storage: the original whole-file writer can never erase custom keys.
    return [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"com.doimty.insulation-customcpu.plist"];
}
static inline NSString *INCustomCPUPlistPath(void) { return INCustomCPUPlistPathDetail(NULL); }
static inline NSDictionary *INCustomCPURead(void) {
    id value = [NSDictionary dictionaryWithContentsOfFile:INCustomCPUPlistPath()];
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}
static inline BOOL INCustomCPUValidMode(id mode) {
    return [mode isKindOfClass:NSString.class] &&
        [@[@"off", @"lowPower", @"fullPower"] containsObject:mode];
}
static inline NSString *INCustomCPUEffectiveOverride(NSDictionary *prefs, NSString *bundleID) {
    if (![prefs[INCustomCPUEnabledKey] respondsToSelector:@selector(boolValue)] ||
        ![prefs[INCustomCPUEnabledKey] boolValue] || !bundleID.length) return nil;
    id modes = prefs[INCustomCPUModesKey];
    id mode = [modes isKindOfClass:NSDictionary.class] ? modes[bundleID] : nil;
    return INCustomCPUValidMode(mode) ? mode : nil;
}
// Caller serializes UI writes on main thread. Always read fresh and merge, never replace
// with a cached dictionary. Runtime must only read this separate file. Original
// global CPU/display writers continue using insulation-prefs.plist without interference.
static inline BOOL INCustomCPUUpdate(void (^mutation)(NSMutableDictionary *)) {
    @synchronized(NSProcessInfo.processInfo) {
        NSString *path = INCustomCPUPlistPath();
        NSData *data = [NSData dataWithContentsOfFile:path];
        id disk = data ? [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainers format:NULL error:NULL] : nil;
        // Never overwrite an unreadable or malformed existing file with an empty dictionary.
        if (data && ![disk isKindOfClass:NSDictionary.class]) return NO;
        if (!data && [[NSFileManager defaultManager] fileExistsAtPath:path]) return NO;
        NSMutableDictionary *merged = disk ? [disk mutableCopy] : [NSMutableDictionary dictionary];
        mutation(merged);
        if (![merged writeToFile:path atomically:YES]) return NO;
        notify_post(INCustomCPUNotification);
        return YES;
    }
}
