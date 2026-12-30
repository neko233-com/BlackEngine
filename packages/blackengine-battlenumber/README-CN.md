# BlackEngine-BattleNumber

BlackEngine 引擎级通用伤害跳字运行时（纯 Wang，确定性模拟，无墙钟/随机源）。
Engine-level floating combat text runtime for BlackEngine: styles, spawn, merge, deterministic motion, pop/fade animation, events, JSON config.

## 功能 / Features

- 样式表：颜色/描边/字号/缩放/暴击缩放/初速/重力/时长/合并窗口/正号显示
- 生成：`Spawn` 数值跳字、`SpawnText` 自定义文本（非空且 ≤32 字符）
- 合并：同样式 + 同单位 + 同层 + 窗口内自动合并数值与连击；暴击可升级缩放；自定义文本永不合并
- 动画：显式欧拉位移与重力；`ScaleAt` 弹跳曲线（0.7→1.2→1.0）；`AlphaAt` 淡入/淡出
- 生命周期与统计：`Update(dtMs)` 过期回收，`SpawnedTotal` / `MergedTotal` / `ExpiredTotal`
- 事件队列：`DrainEvents` 返回 `spawn:` / `merge:` / `expire:` / `clear:`
- 配置：`LoadConfig` 严格校验，错误码 `LastError`
- 资源：`src/resources/manifest.json`、`src/resources/default-styles.json`；夹具 `tests/resources/sample-styles.json`
- 测试：VM + native 双模式（5 用例）

## 主要 API

`New`, `MakeStyle`, `AddStyle`, `FindStyle`, `HasStyle`, `FormatValue`,
`Spawn`, `SpawnText`, `Update`, `Find`, `ActiveCount`, `Progress`, `ScaleAt`, `AlphaAt`, `Clear`, `DrainEvents`, `LoadConfig`.

## 验证 / Verify

```bash
wang test tests/BattleNumber.test.wang
wang test --native tests/BattleNumber.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## 依赖 / Dependencies

- `WangJson` (`https://github.com/neko233-com/wang-json`, branch `main`, exact v3 lock `773cb30ac82968053c8108b3193bffce6f522b84`)。

License: MIT


## Wang 1.0.11 规范源码验证

官方 Wang1.0.11 CWANG=0，Mac ARM64：严格所有权检查 146/4 无诊断，原有 5 个用例分别通过 Source/WBC/native；JSON 资源、字面量和注释不变。官方导入重构仅遇图范围拒绝后执行有边界的限定别名迁移，WangJson773cb30a 的 v3 锁离线保持不变。凭证 `d33c49f8173d00bf717a3e2332a6c16bba57bde8fa42d1fff5925c739a2be0a9`。独立命名安装聚合验证实际通过 [run52846812202](https://github.com/neko233-com/BlackEngine/actions/runs/52846812202)，strict172/6 与代表性 Source marker，准确共享选择器 `mono-audio-combat-v0.1.0`，实际 v3 锁59242dcd，凭证 `5bb0f74fe18650b3158f014f5708434140f380c0570761b8c9911b356afabbc1`。[稳定源码版0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-battlenumber-v0.1.0) 指向完全相同的已验证源码，无单独组件 tag 重复运行声明。仅战斗飘字样式、生成/合并、确定性运动、生命周期与池模型，不代表 UI 渲染器或物理显示。
