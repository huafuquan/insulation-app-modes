#import <Foundation/Foundation.h>
// Exact-label matches only; no prefix guesses or generic safety assurances.
static NSString *INStartupDescription(NSString *label) {
    static NSDictionary<NSString *, NSString *> *descriptions;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        descriptions = @{
            @"com.apple.photoanalysisd": @"用途：照片图库后台分析，涉及回忆、人物及场景/物体搜索。作用依据：同名 macOS 服务手册；当前 iOS label 映射尚未实测。禁用风险：可能影响照片分析和相关搜索结果更新（推测，未做禁用验证）。",
            @"com.apple.GameController.gamecontrollerd": @"用途：协调应用对硬件游戏控制器的访问。作用依据：同名 macOS 服务手册；当前 iOS label 映射尚未实测。禁用风险：可能影响使用 GameController 的手柄访问（推测，未做禁用验证）。"
        };
    });
    NSString *detail = descriptions[label] ?: @"用途尚未核实；禁用影响未确认。";
    return [NSString stringWithFormat:@"launchd 服务标识（不一定对应独立常驻进程）\n%@\ndisabled.plist：true；不是运行状态检测。", detail];
}
