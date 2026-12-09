# a33 候选交付说明

目标：iPhone15,3 / iOS16.2 / RootHide。版本 0.1.43.5+appmode33。

## 本次改动

1. 新增独立 LPMAutoLock.m。SpringBoard 依据授权真机读到的 B24@0:8@16，使用 BOOL 返回及 id 参数；开启返回 NO 且不调用原方法，关闭原对象（含 nil）原样转发并返回原结果。旧 a29 门禁要求 void(BOOL)，会拒绝安装，这是已证实的旧失败原因。没有保留错误 BOOL 参数缓存/重放。
2. Preferences 仅在 updateAutoLockSpecifier 返回 void、无显式参数时安装；DBSSettingsController 不匹配则回退 PSUIDisplayController。先调用原方法，再对 AUTOLOCK 设置 enabled。specifierForID: 与 setProperty:forKey: 也验证 ABI。不硬编码列表，不写时长，不强制永不，不调用猜测缓存 API。
3. profiled 仅对 MCBatterySaverMode 元类 currentBatterySaverRestrictions 返回 nil；关闭调用原方法。该对象可能提供除自动锁定以外的省电限制，nil 可能一并取消；不清除、不编辑 MDM 配置。此签名已在 SpringBoard 读取为 @16@0:8，但 profiled 本身拒绝 Frida 注入，未证明现场 hook 成功。
4. 后台只读统一 hua.insulationhelper.plist，不调用 INStoreRead/迁移/写回/目录锁。路径优先现有 RootHide 映射函数，次选本 dylib 旁 .jbroot；无法映射或数据读取失败一律关闭，不能误读未映射用户域。严格 NSNumber 键，缺省关闭。配置通知重新读取；NSBundle 与 dyld 加载事件仅重试查类安装，dyld 回调异步调度。
5. 仍为单 InsulationHelper.dylib、单注入 plist、单配置。filter 只使用四个 Executables（SpringBoard、Preferences、backboardd、profiled），避免同时 Bundles/Executables 的 OR 语义依赖。唯一 constructor 在 profiled/backboardd 分支立即 return，不会初始化 UI。
6. 原区域新开关排列为帧率限制之后、隐藏颜色之前，默认关闭，无副标题。

## 系统设置省电手动开启修复

用户确认异常时未接电。a32 的代码证据：只要锁屏/低频联动至少一个启用，两个命中条件都为假时，每轮仲裁都返回 OFF；即使用户从系统设置手动开也会被下一轮覆盖。这是可复现的代码路径，未读取异常现场具体开关值，因此不冒称已经现场确认是哪一项。

a33 改为联合联动命中的下降沿拥有 OFF 请求：进入锁屏/低频 OR 为 ON；最后一个命中退出时自动关；观察 OFF 成功立即放弃关闭所有权，之后未命中轮询不再吞掉手动 ON。若退出关闭失败，保留既有有界退避重试到 OFF ACK；并未永久取消退出自动关闭。无联动项/联动开启未命中时允许手动 ON。充电解除开启且接电仍最高强制 OFF，其次始终 ON，其次联动 ON；不是全局假 LPM。原 setter、ARC、回读 ACK 与退避后端不改。

## 冻结范围

原有 addon 源码只改 Entry.m、UI.m、LPMPolicy.h，新增 LPMAutoLock.m。LPMVisual.m（颜色）、LPMRefresh.m（帧率）、Observer.mm 与全部其余原头文件字节冻结。构建与打包脚本有必要增量；历史测试原样保留。ScreenCoreHelper d79 未修改，不加入版本依赖。

## 验证与边界

真实 Mac 执行原生产模块（模拟目标类和 OS 传输，不是伪代码模型），覆盖 BOOL(id) 安装/原对象及原返回值/nil/开关、元类返回与恢复、Prefs 回退及先 orig 后启用、真实磁盘缺失/格式错误/类型错误/只读不写/映射和 .jbroot，另执行唯一入口分流与 LPM 手动开启/OR/退出关闭/失败退避/充电最高/始终开启。

真实 Mac arm64e 交叉编译、ad-hoc 签名并 strict verify；包无维护脚本，无自动安装/注销。本轮无任何设备操作。

**待真机验收候选，不宣称完整选项或实际计时已恢复。** 设置入口解禁、profiled 的下一次省电限制计算与 SB 的下一次更新调用可读取热更新值；没有证据支持强制即时清缓存或重建计时器，因此没有添加猜测 API。开启前已有的限制缓存/当前设置页列表何时重建仍待真机确认，用户选择的时间保持不写。

新增模块无 UIKit 调用，但单 dylib 沿用 a32 链接的公共 Foundation/UIKit/QuartzCore/CoreGraphics/CallKit；因此 profiled 加载该单 dylib 仍会链接 UIKit 等公共框架，不应误称后台模块完全没有 UIKit 动态依赖。没有增加私有 framework 强链接；原 LPM 后端仍按原代码 dlopen LowPowerMode.framework。
