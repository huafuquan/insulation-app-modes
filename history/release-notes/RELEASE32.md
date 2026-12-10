# Insulation Helper a32

版本0.1.43.5+appmode32；基于a31迁移基线，并不代表a31已经用户真机验收。

## 页面
按电量固定三个InsetGrouped区域，共1+5+4行。section0仅“充电解除所有限制条件”，保持chargingRestoreDefault键；section1依次“始终开启系统省电模式”“锁屏自动开启省电模式”“低频自动开启省电模式”“解除省电模式帧率限制”“隐藏省电模式电池颜色”；section2原四项三模式规则，排序不变。颜色无副标题。复用原卡片背景、字体、自动行高和自适应宽度，不设横竖专用重复页面。

## 仲裁
系统省电独立customCPUEnabled，统一SpringBoard main queue评估，通知去重与已有2秒轮询兜底。优先级：Charging或Full且充电解除开启=>OFF；始终开启=>ON；锁屏和已提交原生lowPower联动OR；两联动开启但均不命中=>OFF；没有自动项也没有充电强制=>不接管系统手动状态。锁屏未知按未命中处理，私有setter缺失或ABI不符不调用。充电强制不受thermalOverridesSuspended影响。温控恢复默认保留原总开关和暂停语义。

不新增延迟事务。原生写链原350ms合并机制保留，只在成功提交后触发统一评估；LPM只读实际原厂plist的thermalPowerMode，不使用待提交intent。LPM setter按ScreenCore1.1.6与LowPowerMode.framework真实_PMLowPowerMode接口：BOOL/long long/object。调用后回读真实NSProcessInfo状态，失败指数退避最高60秒。没有全局伪装LPM。

## 单模块与冻结方法
运行包只含InsulationHelper.dylib和同名过滤plist。唯一constructor先严格backboardd分流，再SpringBoard/Preferences，backboardd不执行UI或Observer启动函数。不存在静态链接私有框架，LowPowerMode和AXFrontBoardUtils仅SpringBoard按需dlopen。UIKit/CallKit等公共框架仍是单模块依赖；constructor不能阻止dyld加载单模块静态依赖，不能把此设计描述成backboardd完全不加载公共框架。

0.2.2方法冻结归档不改；集成保留iPhone15,3/20C65/QuartzCore UUID及0x27a290原IMP/完整encoding/TLS作用域门禁，仅新增统一配置与Darwin读取。目标不符则帧率功能不装。若独立0.2.2先加载改写powerStateDidChange:，原IMP门禁会拒绝本模块接管，此时本开关不能控制独立插件；没有擅自卸载、冲突卸载脚本或设备进程操作。

颜色仅提取a26 LPMVisual.m中ABI、replace及battery函数和原输入回放，未携带任何锁屏hook。保持chargingState==0才抑制saver色，低电红、充电及深浅色由原_UIBatteryView行为承担。实际视觉待真机。

## 依赖与协议
Insulation最终Depends为firmware (>= 15.0), com.doimty.insulation, mobilesubstrate (>= 0.9.5000), preferenceloader。原版Insulation无版本约束，移除Helper>=d79依赖，不再要求双包版本同升。ScreenCoreHelper沿用d79二进制且Depends仅mobilesubstrate, preferenceloader，本来没有反向包版本约束，因此不人为制作d80、不改其他功能外观。

互操作基于统一存储协议31和manualIntentV1，不比较包版本串。a31/d79协议不变，当前功能独立可用；更老Helper若仍写旧独立intent配置，不具备此协议能力，新Observer完成迁移后不会读取晚到旧intent，因此该旧ARC默认联动不支持。不能凭取消依赖宣称旧Helper已变兼容，也不能保证旧内存writer消失；需要使用者明确退出旧writer再使用联动。没有为包管理自由牺牲原生ABI校验。

## 迁移
UnifiedStore.h保持a31生产协议不变。首次迁移成功后仍保留四个旧plist：这是防止破坏未知旧writer数据的明确安全保留，不是声称旧文件已经自动清零。完成标记31后只读最终配置。迁移完成以前损坏源不标完成、损坏最终配置拒写；事务锁既有Preferences目录，fresh merge、atomic write、读回，无额外锁配置文件。旧清理工具不运行，使用者必须确认旧writer全部退出再显式清理。

## 锁屏时间未纳入
已证实参考小插件是三进程三hook：SpringBoard updateIdleTimerSettingsForBatterySaverMode:替换体直接返回零不调用orig；Preferences只开启AUTOLOCK入口；profiled上是MCBatterySaverMode元类currentBatterySaverRestrictions返回nil，可能屏蔽整个省电限制对象，不仅锁屏。a26 orig(NO)语义不等于参考no-op，确有差异；a29已改no-op并有profiled路线仍未获得完整选项成功依据。仅静态不能确认目标真实encoding、RootHide读取权限、类装载顺序、原限制对象类别与Preferences子列表缓存。当前没有证据证明一个不走profiled的窄修复能补齐完整原生列表，因此不加入空开关、旧入口、状态或资源，不声称已解决。未清MDM、未猜key。

## 验证与限制
真实Mac编译arm64e、签名校验；真实Foundation执行生产LPMDecision/INLPMEvaluate函数128组合和动态输入、setter ABI、读回、去重与失败退避；3个exec进程各100次生产统一事务并发；原生IN76Write/INWriteGlobal/ManualIntent回归；原96组合模式测试；静态进程/配置/section门禁。系统接口夹具替代真实UIKit/XPC状态，只证明生产控制逻辑，不等于设备系统setter已生效。打包使用USTAR、raw header审计和Linux解包；历史快照测试仍保留已过时失败而非假绿。横竖UI、实际帧率与颜色、设备权限及生命周期未真机验证。没有安装、注销、attach或spawn设备进程。
