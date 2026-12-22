## Why
ChronoArena 的主敌人伤害写死在模拟内。需要让策划在项目里修改数值，原生玩家使用经校验的同一份内容。

## What Changes
- 为现有 Agent CLI 增加 DataAsset 整数字段编辑，WAL1 资源库接收 .asset。
- ChronoArena 以 GUID 引用 EnemyStats，默认玩家在启动时从导入目录读取，新增一次受击验收。
- 用同一 combat 组的 EnemyImpact 控制受击停顿。Agent CLI 可预览多文件编辑，再通过增量导入一次切换有效版本。
- 增量验收分别记录严格入口、原生编译、配置拒绝后的旧版读回和固定回放。修正普通按键绑定的持有路径与固定步长极值计数，保持共享绑定和活快照接口。

## Impact
涉及 AgentCli、asset-library、ChronoArena。沿用现有文件格式和导入流程，不改变依赖锁和基准回放。
