#import <Foundation/Foundation.h>
// Exact-label display contract: only purpose and consequences. Evidence belongs in external report.
// Parent research must replace/extend this dictionary, retaining the two-item output contract.
static NSString *INStartupDescription(NSString *label) {
    static NSDictionary<NSString *, NSArray<NSString *> *> *descriptions;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        descriptions = @{
            @"com.apple.photoanalysisd": @[@"可能负责照片图库后台分析，包括人物、回忆及搜索；当前 iOS 对应关系尚未实测。", @"可能影响照片分析和相关搜索结果更新，未做禁用验证。"],
            @"com.apple.GameController.gamecontrollerd": @[@"可能协调应用对硬件游戏控制器的访问；当前 iOS 对应关系尚未实测。", @"可能影响游戏手柄访问，未做禁用验证。"]
        };
    });
    NSArray<NSString *> *entry = descriptions[label];
    return [NSString stringWithFormat:@"作用：%@\n禁用后果：%@", entry.count == 2 ? entry[0] : @"尚未核实。", entry.count == 2 ? entry[1] : @"影响未知，不能据此判断可以安全禁用。"];
}
