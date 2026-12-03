# 架构

## 已实现边界

T0 提供 Godot 项目、Control 启动场景和测试入口。T1 原型现有 `GameClock`、角色状态与人格构筑、Action FSM、资源/日程调度、Utility AI、`SimulationEngine`、`SimulationController` 及原生调试面板。T1 仍需图形界面人工检查与 Standard 引擎验证；不要据此宣称阶段验收全部完成。

- 表现层读取独立快照并提交命令；[simulation_debug.gd](../game/ui/simulation_debug.gd) 不直接修改角色状态。
- 驱动/应用层的 `SimulationController` 接收现实 `delta` 并累计固定 Tick；`SimulationEngine` 按边界处理命令、日程、自主决策、状态推进及事件。
- 模拟层中的时钟、角色、人格、行动和调度器不读取场景节点、系统日期或帧率。
- 静态 `ActionDef` 与运行时 `ActionInstance` 分离；资源预约表由 scheduler 管理，联合活动使用同一个 instance ID。
- 数据层快照供测试及调试 UI 使用；正式存档格式、版本迁移和扩展内容包尚未实现。

命令是请求，事件是已发生结果。当前固定顺序为：处理 Tick 边界命令、到期计划、自主请求与行动仲裁；应用基础需求和每个运行行动的效果；推进时钟；记录完成、跨日/月或年度结束事件；最后通知观察者。模拟仍为单线程；联合行动的角色绑定和资源预约须全成或全败。

时间采用整数游戏分钟，逻辑 Tick 为5分钟；默认1×每2现实秒一个Tick。年度边界为525,600分钟。金额仍未实现。没有随机选择时当前模拟确定性来自稳定 ID 和请求顺序；正式随机流与持久化重演状态仍属后续工作。详见 [GDD §3、§5、§17–18](GDD.md) 与 [T1 手写开发指南](tech/T1_Time_and_Character_Guide.md)。
