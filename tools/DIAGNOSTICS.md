# appmode3 临时有界诊断（包外说明）

目的：定位独立 addon 菜单正常但自动模式不生效的实际阻断，不是宣称已修复设备根因。设备目标：iPhone14ProMax / iOS16.2 / RootHide / 原版 Insulation 0.1.43.3。本次 UI 保留已验证的原 init 修复，复用原卡片并按应用元数据过滤内部服务；诊断补丁不改变 filters、Manifest、模式排序、TTL 或版本/完整性门控。

## 记录与边界

- 两个 constructor 立即向默认 os_log 写一条到达标记；文件通道/dlopen 延迟到主队列，避免在 constructor loader-lock 内额外加载库。
- 主诊断 subsystem=`io.github.huafuquan.insulation-appmodes`，category=`appmode3`，default/error 级别。路径以 public 字符串记录，不含偏好完整字典或前台 app 列表；分享前检查隐私。
- 文件：RootHide `jbroot_alloc("/var/mobile/Library/Logs")` 下 `InsulationAppModes-appmode3-thermalmonitord.log`、`InsulationAppModes-appmode3-SpringBoard.log`。不依赖原 `InsulationPrefsPlistPath`，不扫描/硬编码随机 root，不 raw-path fallback。
- mapper 首选 addon 自身 image 目录下 `.jbroot/usr/lib/libroothide.dylib` 的显式 RTLD_LOCAL handle，再尝试 RTLD_DEFAULT 的 `jbroot_alloc`。依据现有 RootHide devkit tbd install-name 和头文件的分配/free 契约；这是设备待验证的解析策略，失败由 os_log 显示 unresolved。
- 不创建/chmod 共享目录。文件 0600，O_NOFOLLOW，要求 regular file / 单链接 / owner 为当前 euid。映射、open、write 或权限失败不阻断 addon，统一日志保留状态；不要为了收集而放宽文件权限。
- 单文件累计约 256KiB 上限（最多超出一条），不轮转、不截断既有日志。每进程启动后最多记录 15 分钟；重启进程重开窗口，文件仍受累计上限限制。固定 16 个去重状态槽，无无界内存历史。
- Runtime hook 只加四个 relaxed 原子计数，不在 hook 中调用诊断、日志、文件 IO 或新增字符串构造。主队列每 10 个 timer ticks 汇总 calls/caller/path/replaced，仅计数变化输出；每 30 ticks 采样租约 stamp/age。主队列阻塞时不保证真实秒数。
- 其余仅状态变化输出：notify 注册/读写/post 状态、enabled、实际偏好解析分支 original/mapped/raw-fallback、文件路径/存在/可读、install image、unexpected IMP owner/offset、timeout、完整性失败阶段、Observer 首原因及 counts。
- 自定义偏好路径保留 appmode2 原行为；新增 Detail 接口只暴露实际分支。诊断显式加载 libroothide 可能改变进程的 loaded image 集合；RTLD_LOCAL 不主动全局导出，但运行时仍应比较日志中的实际符号来源。不能把诊断版本的符号可见性直接当作旧版已证实结果。

## 唯一运行逻辑修正

AXFrontBoardUtils 的加载前检查从仅 foreground-visible 一个 selector 改为检查全部五个必需 AX selectors；任意缺失才尝试加载，加载后报告仍缺失项。保留原能力/ABI检查、unknown 退回全局与 incomplete 保护。未把 unknown 当 visible。

## 收集

1. 通过正常包管理流程装入临时诊断版本；不额外扩大注入范围、不覆盖原 vendor 文件。确认两个目标进程已在正常流程重新加载 addon。
2. 开始后 15 分钟内：解锁，单独前台打开已配置且与全局模式不同的 app，等约 6 秒；切未配置 app，等约 6 秒；锁屏，等约 6 秒。不需要制造 CPU 满载。
3. 在设备 RootHide bootstrap shell 运行：

   `sh collect-appmode3.sh /你选择的导出目录 /实际安装的/Library/MobileSubstrate/DynamicLibraries`

   第二参数默认 `/Library/MobileSubstrate/DynamicLibraries`。脚本通过该目录 `.jbroot` symlink 解析同一 RootHide 根，不枚举随机目录。若 bootstrap shell 的路径呈现不同，请给实际安装目录；不要直接给猜测的随机 root。读取 root 拥有的 thermalmonitord 日志可能需要正常管理员权限。
4. 输出包含两个文件日志、collector-status.txt、包版本与最近 20 分钟匹配的 unified log（若 log CLI 存在且有读取权限）。脚本只读来源，不删除、不改偏好、不执行 notify、不终止进程。文件通道不可用时看 unified log 的 errno；统一日志也可能因系统留存策略缺失，不能把“无日志”直接当作未执行。

## 判读

- 只有 constructor，没有 main-queue 摘要：先排主队列初始化未到达。
- 无 runtime constructor：排注入、信任、过滤；不是模式算法结论。
- install timeout=image-absent：原 image 没出现；unexpected-dictionary-IMP：比较 owner+offset，不强行覆盖。
- install blocked：按 header/uuid-layout/text-sha256/selector-stub 阶段处理，禁止放宽 Manifest。
- Observer reason=disabled/lock-capability-unknown/enumerator-absent-or-ABI-mismatch/scene-*-capability-unknown：据首原因定位；counts 为该次集合。
- Observer code 非零，Runtime lease 无效：排 notify、时间戳、心跳。
- Preferences 保存成功但 Runtime/Observer enabled=false：比对实际 custom path / branch / readable。
- installed 且 effective 非零，caller 计数不增长：排原 apply 读取调用链；caller 增长而 path 不增长：路径 gate 阻断已得到证据。
- replacement 增长：覆盖已到达；仍无预期效果则继续检查原 apply/硬件策略，不能再说 addon 完全没触发。

## 本地验证与设备边界

`sh tools/build-local-diagnostic.sh` 在本机 Apple LLVM 分别编译 arm64/arm64e（-Wall -Wextra -Werror），链接 Foundation/objc/libc++（Observer 另有 UIKit），合并并 ldid ad-hoc 签名。-nostdinc++ 避免本地不完整宿主 libc++ 头；没有使用 C++ 标准库头。输出在 local-diagnostic-check，不进入 stage，不是可直接宣称设备兼容的 deb。

`tests/test_diagnostic.py` 验证 hook 不含诊断/文件日志调用、四原子计数、采样边界、RootHide 日志解析不依赖原Prefs函数、全部 AX selectors；另运行原 runtime 与 policy tests。未在目标设备执行，静态测试不证明注入/路径/通知/性能生效。

## 删除条件和清理清单

取得一次完整三段证据（Observer reason/code → Runtime lease/install → hook counters）并确认根因后，退出临时诊断发布：

1. 移除 Runtime/Observer 的 Diagnostic.h 引入、constructor 标记、诊断状态/原子计数与定时汇总；移除 Diagnostic.h。
2. 共享 CustomCPUPreferences.h 的 Detail 分支输出可恢复原无参数函数；不改变已经验证的偏好语义。
3. 保留已验证的全部 AX selector 加载检查；删除其中诊断输出即可，不回退明确缺陷修正。
4. 先卸载/替换诊断 addon，再由有权限的文件管理器仅删除上述两个 appmode3 日志；不要删整个 Logs 目录，不要删 insulation 原/自定义偏好。运行中的已打开文件被删除会暂时继续占用空间，因此先让诊断 addon 停止加载。
5. 清除导出的 collector 目录及本地 local-diagnostic-check（确认不再需要证据后）。统一日志由 iOS 自动管理，不要求/不尝试清空整个系统日志。
6. tools/collect-appmode3.sh、tools/build-local-diagnostic.sh、tests/test_diagnostic.py 和本说明均为包外材料，不应放入 deb。
