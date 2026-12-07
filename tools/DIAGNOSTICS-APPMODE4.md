# appmode4 修复候选：临时一键诊断

用途：定位 Observer 发布 → Runtime 租约/验证/安装 → hook 命中 → apply 通知发送链。未经过目标设备验收，通知发送成功不等于策略执行成功。

设置原自定义入口内“复制诊断信息”，点击即复制并显示系统确认。无需 Filza、shell 或读取 root 0600 文件。复制内容含候选标记、配置可读性/启用、各进程构造和初始化时间、心跳、Runtime 安装和重试次数、验证拒绝码、Observer 最新发布码/时间/notify 状态、租约、hook 四原子计数、apply 最近发送时间和状态。无 app 清单、app ID、凭据、设备标识或 jbroot 路径。

通道为固定前缀 com.doimty.insulation.appmode4.diag. 的数字 Darwin notify state。每个发布进程最多64个保留token；Runtime 私有串行队列、Observer主队列各自拥有状态，无多线程字典访问。设置只读这些固定名称，读取token及时取消。状态无认证且非事务快照，仅作诊断，不参与权限、安全或模式决策。其他本地进程可能伪造此诊断，所以不能视为强证明。发布端/读取端权限或沙盒限制仍需设备验证。零值预留unknown，每个实际值+1编码。缺失或心跳过期显示unknown，不以缺响应推断未注入。

Runtime 不再依赖 daemon main queue；私有serial初始化、通知处理和1秒timer。移除60次后永久放弃：image/IMP暂不可用持续限频重试；UUID/代码完整性/selector stub失败和竞争hook依旧终止且不放宽验证。保留原caller gate及apply事件名；notify_post成功后才提交去重状态，失败重试。无原plist写入、daemon杀进程或CLI执行，不扩大注入。

Observer reason码：1 disabled，2 locked，3 lock-capability-unknown，4 enumerator ABI不可用，5 no-custom-visible-app，6 published，7 too-many-scenes，8 valid未知，9 system未知，10 owner未知，11 screen未知，12 visible未知，13 occluded未知，14 bundle未知，15 effective未知，16 exception；0其他。rejection：1 header，2 missing UUID/text，3 UUID/subtype/layout，4 SHA256，5 selector stub，6 competing hook。wait：1 image absent，2 unexpected IMP。模式0 follow，1 off，2 lowPower，3 fullPower。

## 删除条件与包外清理

取得完整三段证据并定位根因，且目标设备验收后移除临时DiagnosticState.h/Diagnostic.h、诊断发布/采样、复制按钮及reason映射，保留验证通过的运行修复和初始化生命周期修复。不要回退通知失败重试、AX完整能力检查、原模式/四开关及分屏仲裁。

候选不再创建appmode3日志。旧版遗留的 InsulationAppModes-appmode3-thermalmonitord.log、InsulationAppModes-appmode3-SpringBoard.log 可在旧诊断addon停止加载后，由正常有权限方式仅删除这两个文件；无须为本候选收集它们。不删除Logs目录、原/自定义偏好，不清空系统统一日志。notify token随进程退出由系统释放，不创建额外磁盘状态文件。

本说明、tests、build-local脚本、旧collect-appmode3.sh和本地编译输出都属于包外材料，不应加入deb。确认不再需要证据后清除旧导出collector目录及本地构建目录。分享报告无需提供设备日志或真实RootHide路径。
