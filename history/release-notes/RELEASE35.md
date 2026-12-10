# appmode35

版本：0.1.43.5+appmode35。仅增加 BatteryChartColor.m 与 Entry.m 中 Preferences 分支的一次启动调用。a34 其余 addon 源码逐字节冻结；不改 Helper 配对项目及其它功能。

## 行为
- 复用统一 hua.insulationhelper.plist 的 lpmColor；通知时只读纯快照，无事务、迁移、写入或模型修改。
- Preferences 内 BatteryUsageUI 精确 UUID b7c6be3e-a4cf-3259-aeae-7e5766797e6c 才可安装。
- 0x58970 原40字节、0x58948 红40字节、0x435ac 红优先布局48字节全部吻合才调用现有 MSHookFunction。
- 开启时仅令已证实的绘制黄色条件返回 false，沿原 High 正常色路径；关闭/配置缺失、损坏或类型错误时调用原 Swift getter。历史桶同样使用绘制路径，不改历史数据。
- 红先判断逻辑保留。活动与充电绘制函数未改。未做 UIColor 全局替换、未写 flags、未伪造 NSProcessInfo。没有声称后端 flags bit2 的正式名称已被证明。
- backend 仅 dlsym 已存在 MSHookFunction；缺失时不 hook、不 dlopen。模块 UUID/字节不匹配安全停用。MSHookFunction 无返回状态，依赖其同步成功时提供原 trampoline 的既有契约；若异常返回空 trampoline，替换函数有空指针保护（false），不能把这种后端故障声称为原行为完整恢复。

## ABI/构建
使用 swift_context/self x20、swiftcall/bool w0；函数指针按函数PAC key/zero discriminator重新签名。Mac arm64e 对象反汇编必须确认 strip/sign 后端与 trampoline、braaz 原指针、replacement 不改变 x20。原指针原子发布。
实际 Mac 构建用 /Users/builder/theos/sdks/iPhoneOS16.5.sdk。该目录内 SDKSettings 自报 iOS 16.4，报告不把目录名当成内部版本证明。target arm64e-apple-ios14.0；包沿用 RootHide iphoneos-arm64e 和原有依赖。

## 验证边界
Mac 原生执行生产 getter/guard/config 函数（32组开关/flags、红优先、UUID/函数字节/调用布局 mismatch、配置读取失败）、统一存储/充电/自动锁屏策略与入口回归。生产全部对象 ARC 编译，strip -x、ad-hoc codesign --verify --strict。USTAR raw audit 与 Linux dpkg-deb 解包、完整 source manifest 同源核验。
a34 颜色/帧率/锁屏模块字节冻结并再次 ARC 编译，不等同于 UIKit/硬件动态验收。历史 unittest discovery 保留但不作生产门禁；历史 a32 harness 引用已被 a33 废弃的 INLPMDecision，不宣称通过。
未安装、未注入设备、未重启/注销；没有真机视觉验收。现有图表是否立即自行重绘由系统决定，本版不强制刷新历史模型。包签名/静态ABI通过也不等于在目标 bootstrap 上已成功加载。
