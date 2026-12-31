# BlackEngine-template-SLG

纯 Wang 回合制格点策略模板核心。`src/Strategy.wang` 提供 8×8 棋盘边界、地形阻挡、单位移动范围、攻击距离与伤害、行动次数和中央据点控制。移动与战斗由调用方显式推进；单位状态只受命令序列影响。

```powershell
wang run src/main.wang
```

玩法 API：`New()` 创建战局，`battle.Move()` 移动单位，`battle.Attack()` 结算一次攻击，`battle.EndTurn()` 切换阵营并结算据点，`Demo()` 演示击退据点守军并占点。坐标、单位阵容、地形和胜利分数都可以在 `Strategy.wang` 中替换。当前包提供战术规则核心，地图显示、战役进度、单位资源和输入 UI 可由项目接入。

英文说明见 [README.md](README.md)。

## Wang 1.0.11 无界面验收

Mac ARM64 官方编译器（CWANG=0）实际通过 strict 11/2、原有 5 项分别 Source/WBC/Native；原有应用入口及模型不变。Linux x64 独立验收使用官方生成 v3 锁 e43e44a0，准确安装同一分支提交 edd5de3e 后，实际严格检查并运行原应用入口，输出一致。[验收记录](https://github.com/neko233-com/BlackEngine/actions/runs/52879920112)。独立源码标签 [slg-template-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/slg-template-v0.1.0) 固定上述源码；不代表再次运行标签测试或库导入 API。无视觉渲染、设备、生产规模或玩法质量声明。
