# Insulation Helper a37 — event-driven candidate

基线为 a36 交付 actual-source；101 个归档文件与 source 全量逐字节相同。保持规则/排序、ARC 手动 revision、电量 suppression、LPM 双向同步、锁屏解限、帧率、颜色、图表及横竖屏 UI 原实现。只修改 Observer.mm / GlobalPolicy.h，新增两个事件头；单 dylib。

- 移除 Observer 全部 2s 常驻 poll，不添加任何替代常驻 poll。
- 电量、电源状态、LPM 用公开通知；通话 CXCallObserver delegate，合并期间到达的事件保留尾随 refresh。
- 配置内存快照来自 Immutable plist；配置/手动通知失效；启动、lockstate、active 边界同步。
- FBScene settings/activate/deactivate/invalidate 后触发；ScreenCore 1.1.6 真实方法类型门控的 session transition/detach/finish、dock geometry 后触发。没有制造假通知或假 API。
- 事件在 main 合并，350ms 一次性提交可取消，generation 拒绝过期任务，fresh 全配置+手动 revision 核对。
- 结果等于磁盘 mode 不写文件、不发 thermal execute notification、不调用温控执行链。明确手动操作仍经原 ManualIntent revision 写入，不因相同 mode 被去重。

## 重要限制 — 不是无条件生产验收

本地 iOS16 RuntimeBrowser FBScene 头证明上述 selector 存在，不证明所有 overload 都汇入所 hook 的三参 settings、双参 activation。ScreenCore 1.1.6 方法元数据证明其会话/几何回调存在，不证明所有 container view-only occlusion/hidden/z-order/动画完成变化都经这些入口。AXFrontBoard 可见性 getter 的底层失效通知尚无可靠已验证来源，hosted scene 是否总在 manager 集合中也未经目标设备验证。因此不能宣称“所有可见集合变化完整即时覆盖”。没有偷偷保留 poll；若某路径只改 UIKit host 状态而不触发上述事件，将到下一次已覆盖事件/解锁/active 才同步。不能用此候选包声称实现零遗漏 ScreenCore 可见性。

MSHookMessageEx 动态解析/完整参数检查失败会不装事件 hook，无常驻重试；bundle load 再检查。没有长期诊断日志和临时注入探针。没有安装、注销、上源或更改仓库可见性。

测试区分：macOS SDK 真实编译、签名、Mach-O ABI、USTAR deb、源码哈希属真实工具链检查；生产函数提取 harness 的 UIKit/FBScene/通知传输是 mock，不是真机。目标 iPhone15,3 / iOS16.2 / RootHide 事件时序、ScreenCore 实际显示、LPM entitlement、PAC 注入均需真机验收。
