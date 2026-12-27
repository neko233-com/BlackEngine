# BlackEngine-template-SLG

纯 Wang 回合制格点策略模板核心。`src/Strategy.wang` 提供 8×8 棋盘边界、地形阻挡、单位移动范围、攻击距离与伤害、行动次数和中央据点控制。移动与战斗由调用方显式推进；单位状态只受命令序列影响。

```powershell
wang run src/main.wang
```

玩法 API：`New()` 创建战局，`battle.Move()` 移动单位，`battle.Attack()` 结算一次攻击，`battle.EndTurn()` 切换阵营并结算据点，`Demo()` 演示击退据点守军并占点。坐标、单位阵容、地形和胜利分数都可以在 `Strategy.wang` 中替换。当前包提供战术规则核心，地图显示、战役进度、单位资源和输入 UI 可由项目接入。

英文说明见 [README.md](README.md)。
