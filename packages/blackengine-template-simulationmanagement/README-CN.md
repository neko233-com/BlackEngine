# BlackEngine-template-SimulationManagement

纯 Wang 的模拟经营玩法核心。`src/Settlement.wang` 使用日 tick 结算人口、幸福度、农场食物、工坊商品、商店销售、建造花费与日常维护。状态只由显式的 `AdvanceDay()`、`Build()` 和 `AssignWorkers()` 修改，适合扩展成城镇、农场、工厂或商店经营游戏。

```powershell
wang run src/main.wang
```

玩法 API：`New()` 创建聚落，`state.Build(kind)` 消耗资源建造设施，`state.AssignWorkers()` 检查人口和设施容量后分配工人，`state.AdvanceDay()` 结算一天，`Demo()` 运行一周示例。规则使用整数资源和固定日序号，不读取墙钟或随机数。当前包提供经营模拟核心；项目可接入地图、建筑实例、任务、存档与多语言 UI。

英文说明见 [README.md](README.md)。
