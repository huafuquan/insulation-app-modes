#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <notify.h>
#include <math.h>

// Shared by UI and Observer. Modes deliberately match original InsulationModeValues.
// Missing bundle identifier = follow original global mode; enable flag does not erase modes.
static NSString * const INCustomCPUEnabledKey = @"customCPUEnabled";
static NSString * const INCustomCPUModesKey = @"customCPUModes";
static const char * const INCustomCPUNotification = "com.doimty.insulation.customcpu.changed";
static inline NSString *INCustomCPUPlistPath(void) {
    NSString *(*original)(void) = (NSString *(*)(void))dlsym(RTLD_DEFAULT, "InsulationPrefsPlistPath");
    NSString *path = original ? original() : nil;
    if (![path isKindOfClass:NSString.class] || !path.length) {
        path = @"/var/mobile/Library/Preferences/com.doimty.insulation-prefs.plist";
        // Original function calls jbroot(NSString *); preserve that mapping when available.
        NSString *(*map)(NSString *) = (NSString *(*)(NSString *))dlsym(RTLD_DEFAULT, "_Z6jbrootP8NSString");
        NSString *mapped = map ? map(path) : nil;
        if (mapped.length) path = mapped;
    }
    // Separate storage: the original whole-file writer can never erase custom keys.
    return [[path stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"com.doimty.insulation-customcpu.plist"];
}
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
// Optional modes: absence means disabled; off remains an explicit valid selection.
static NSString * const INChargingDefaultKey = @"chargingRestoreDefault";
static NSString * const INCallModeKey = @"callMode";
static NSString * const INLockModeKey = @"lockScreenMode";
static NSString * const INBatteryModeKey = @"batteryMode";
static NSString * const INBatteryThresholdKey = @"batteryThreshold";
static NSString * const INLowBatteryModeKey = @"lowBatteryMode";
static NSString * const INLowBatteryThresholdKey = @"lowBatteryThreshold";
static inline NSInteger INRuleThreshold(NSDictionary *prefs, NSString *key) {
    id n = prefs[key];
    if (![n isKindOfClass:NSNumber.class]) return 0;
    double d = [n doubleValue];
    return isfinite(d) && d >= 0 && d <= 100 && floor(d) == d ? (NSInteger)d : 0;
}
static inline NSInteger INBatteryThreshold(NSDictionary *prefs) {
    return INRuleThreshold(prefs, INBatteryThresholdKey);
}
// Policy branch only. Never changes or masks the user's master switch.
static inline BOOL INChargingRestoresDefault(NSDictionary *prefs, UIDeviceBatteryState state) {
    id enabled = prefs[INCustomCPUEnabledKey], charging = prefs[INChargingDefaultKey];
    return [enabled respondsToSelector:@selector(boolValue)] && [enabled boolValue] &&
        [charging respondsToSelector:@selector(boolValue)] && [charging boolValue] &&
        (state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull);
}
// Higher priority rules only. nil means continue to app/default arbitration.
static inline NSString *INRuleOverride(NSDictionary *prefs, BOOL locked, BOOL connectedCall, float level) {
    if (![prefs[INCustomCPUEnabledKey] boolValue]) return nil;
    id lockMode = prefs[INLockModeKey];
    if (locked && INCustomCPUValidMode(lockMode)) return lockMode;
    id callMode = prefs[INCallModeKey];
    if (connectedCall && INCustomCPUValidMode(callMode)) return callMode;
    BOOL known = isfinite(level) && level >= 0 && level <= 1;
    NSInteger low = INRuleThreshold(prefs, INLowBatteryThresholdKey);
    id lowMode = prefs[INLowBatteryModeKey];
    if (low > 0 && known && level <= (float)low / 100.0f && INCustomCPUValidMode(lowMode)) return lowMode;
    NSInteger threshold = INBatteryThreshold(prefs);
    id mode = prefs[INBatteryModeKey];
    // Compare in UIDevice's float domain: exact >=, without rounding a lower
    // fractional level up to the threshold. Equal 0.70f compares equal to 70/100.f.
    BOOL meets = isfinite(level) && level >= 0 && level <= 1 && level >= (float)threshold / 100.0f;
    if (threshold > 0 && meets && INCustomCPUValidMode(mode)) return mode;
    return nil;
}
// Caller serializes UI writes on main thread. Always read fresh and merge, never replace
// with a cached dictionary. Observer owns its separate default-state file. Original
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
