# BlackEngine-template-SimulationManagement

纯 Wang 的模拟经营玩法核心。`src/Settlement.wang` 使用日 tick 结算人口、幸福度、农场食物、工坊商品、商店销售、建造花费与日常维护。状态只由显式的 `AdvanceDay()`、`Build()` 和 `AssignWorkers()` 修改，适合扩展成城镇、农场、工厂或商店经营游戏。

```powershell
wang run src/main.wang
```

玩法 API：`New()` 创建聚落，`state.Build(kind)` 消耗资源建造设施，`state.AssignWorkers()` 检查人口和设施容量后分配工人，`state.AdvanceDay()` 结算一天，`Demo()` 运行一周示例。规则使用整数资源和固定日序号，不读取墙钟或随机数。当前包提供经营模拟核心；项目可接入地图、建筑实例、任务、存档与多语言 UI。

英文说明见 [README.md](README.md)。

## Wang 1.0.11 无界面验收

Mac ARM64 官方编译器（CWANG=0）实际通过 strict 8/2、原有 6 项分别 Source/WBC/Native；原有应用入口及模型不变。Linux x64 独立验收使用官方生成 v3 锁 e43e44a0，准确安装同一分支提交 edd5de3e 后，实际严格检查并运行原应用入口，输出一致。[验收记录](https://github.com/neko233-com/BlackEngine/actions/runs/52879920112)。独立源码标签 [simulation-management-template-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/simulation-management-template-v0.1.0) 固定上述源码；不代表再次运行标签测试或库导入 API。无视觉渲染、设备、生产规模或玩法质量声明。
