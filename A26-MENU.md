# a26 最终菜单顺序

1. 充电解除所有限制条件
2. 始终开启系统省电模式
3. 锁屏自动开启省电模式
4. 低频自动开启省电模式
5. 解除省电模式帧率限制
6. 解除省电模式锁屏限制
7. 隐藏省电模式电池颜色

充电行保留在section 0，其余六项在section 1。显示与写入映射均为 lpmAlways、lpmLock、lpmLowMode、lpmRefresh、lpmAutoLock、lpmColor；没有改动持久化键名或功能实现。锁屏提示索引4，颜色提示索引5。test_a26新增顺序与两处键映射断言。
