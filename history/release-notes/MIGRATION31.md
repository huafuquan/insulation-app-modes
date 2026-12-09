# Insulation Helper a31 / ScreenCore Helper d79

本版只做模块、配置及命名迁移，不含a24–29新LPM或待后续六项电池功能。

## 标识
- hua.insulationhelper；Name Insulation Helper；Author/Maintainer hua；0.1.43.5+appmode31。
- 唯一补丁配置 hua.insulationhelper.plist（与原厂配置同目录，保留jbroot映射）。
- 单运行模块 InsulationHelper.dylib / InsulationHelper.plist；Bundles仅com.apple.springboard、com.apple.Preferences。
- Helper保持com.hua.screencorehelper，0.7.79~stheno15+drawer79。
- Replaces/Conflicts/Provides覆盖旧io.github.huafuquan.insulation-appmodes。Linux隔离root实际dpkg先unpack旧包再unpack新包，确认旧双dylib及双过滤plist被移除，只剩新模块及新过滤plist。架构在测试中强制覆盖，未在设备安装。

## 配置事务
UnifiedStore.h是两工程相同协议：打开稳定既有Preferences目录flock，锁内fresh-read、保留未知字段、执行修改、atomic write、readback equality；不锁rename目标inode、不创建常驻锁文件。UI/Observer状态/ARC intent均经过此真实生产事务。
迁移旧customcpu全字典字段；appmode6-state到appmode6State；battery-cycle-v1到batteryCycleV1；manual-intent-v1到manualIntentV1。最终新配置存在字段优先，嵌套状态写入继续保留未知字段。成功才写insulationHelperStoreProtocol=31；该标记阻止常规运行继续读取旧文件。任一旧文件损坏则不写完成标记并保留旧文件；最终文件损坏则拒绝写入。
原厂com.doimty.insulation-prefs.plist不合并、不删除。原有模式写链继续按已验收原生协议修改原厂thermalPowerMode和suspension逻辑，未重构原厂writer。

## 必须双包及进程边界
新Insulation包依赖Helper>=d79；不支持新旧注入代码同时活动。仅换磁盘包不会替换内存中的a30/d78：使用者须在维护窗口完成双包替换，并由自己明确重载SpringBoard、Preferences及任何旧Helper注入宿主后才使用设置/ARC。未完成重载期间不得切换模式或修改规则。d78旧intent不与新协议互操作；新协议完成标记后忽略旧文件，避免晚到旧intent覆盖最终配置。没有伪称安装本包可阻止内存中的旧代码。
本交付没有安装、注销、attach、spawn手机进程，也没有自动运行清理。

## 旧文件安全清理
运行包不装maintainer脚本，不自动删数据。tools/cleanup-legacy.mm为包外操作工具，需Foundation编译，参数必须显式声明 --paired-a31-d79-reloaded-no-old-writers；操作者先确认双包及所有旧writer已退出。工具先执行生产迁移及readback，再持目录锁确认协议标记和所有旧文件均可解析，仅删四个明确旧补丁plist及旧manual .lock。损坏/写失败不删。若有未升级旧writer，绝不可调用；门禁是显式维护声明，不是无法证明的PID自动探测。清理后必要配置/状态只有最终plist。

## 最小精简与行为证据
- UI/Observer constructor改为导出C启动函数，Entry.m唯一constructor按bundle分流。
- INCPUEntryCell改UITableViewCell donor；方法仍复制到实际InsulationCardCell子类。test_a31断言donor整个implementation无super消息。未改其布局、文案、参数或方法体。
- 移除INStatePath、INBatteryStatePath、INManualPath普通运行路径；旧文件名仅迁移/清理读取存在。
- 删除旧独立manual lock writer、UI进程内锁whole-file writer；统一fresh merge。
- 构建移除双dylib/双过滤循环，不链接Preferences.framework，实际otool验证InsulationHelper无该依赖。
- 新包不携带历史源码/测试/诊断工具；源码历史仍保留包外归档，未删错误处理或原生ABI防护。

## 测试范围
真实Mac Foundation执行生产头文件和函数，而非重建Python伪模型：3个exec进程各100次分别UI规则、Observer BatterySave、ARC ManualWrite，三个结果及未知字段同时保留；重复迁移、新值优先、readback、损坏最终配置、写失败保留旧源；BatteryManual真实抑制和重启；IN76Write/INWriteGlobal真实原生链同值不execute、悬停恢复、原厂四开关/未知字段保留、原厂原生通知次数、部分提交失败。
policy测试96组合通过；真实UIKit视觉和设备生命周期未在设备验收，不能把编译/静态donor检查声称为用户真机确认稳定。
历史测试明确过时，未改为假绿；构建日志保留历史发现失败，当前强门禁使用policy/a31/a31_native。
