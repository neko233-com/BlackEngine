# BlackEngine-Quest

[English](README.md) | **中文**

BlackEngine 任务运行时：任务定义、前置依赖、带进度钳制的目标、自动完成、领取状态、奖励元数据、事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 任务定义：目标、前置任务与奖励元数据（`AddQuest`）
- 状态机：`locked` -> `active` -> `completed` -> `claimed`（`Status`、`IsActive`、`IsCompleted`、`IsClaimed`）
- `Start` 校验前置任务；`AddProgress` 钳制到目标值，所有目标达成后自动完成
- `Claim`、`ProgressOf`、`RewardCount`、`RewardAt`
- `DrainEvents` 事件日志（`start:`、`progress:`、`complete:`、`claim:`）与 `LoadConfig` JSON 加载
- 默认资源位于 `src/resources/`，测试夹具位于 `tests/resources/`

## 目录结构

```
BlackEngine-Quest/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-quests.json
└── tests/
    ├── Quest.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-quests.json
```

## API 概览

- `New`, `AddQuest`, `FindDef`, `FindState`
- `Status`, `IsActive`, `IsCompleted`, `IsClaimed`, `Start`, `ProgressOf`, `AddProgress`
- `Claim`, `RewardCount`, `RewardAt`, `DrainEvents`, `LoadConfig(box, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-quests.json`；测试夹具：`tests/resources/sample-quests.json`
- 测试：`Quest.test.wang`（2）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 在库根目录执行：

```bash
wang test tests/Quest.test.wang
wang test --native tests/Quest.test.wang
```

## 许可证

见 `LICENSE`。

## 本次源码验证范围

Wang1.0.11 Mac ARM64 CWANG=0 所有权严格检查零诊断（140 函数/4 模块），原有 4 个用例分别在 Source/WBC/native 三种模式全部通过，保留资源 JSON、字符串与断言。`WangJson` 采用实际 v3 锁定分支 `773cb30ac82968053c8108b3193bffce6f522b84`，离线锁不变。四库聚合源码凭据 `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`。独立四库实际依赖图严格检查 266/8 零诊断及 Source API 验证 [run52841444734](https://github.com/neko233-com/BlackEngine/actions/runs/52841444734)，共享标签 mono-narrative-locale-v0.1.0 指向同一源码，锁 `cd68ffa2e87c3e0c0b17ae2ddab3094c21a7b5528c7e2a64f010c27a64347276`，凭据 `8d230cc4f884eeabc5935b497b054c0e1ce638ee9c2913ede70f451cea344cd8`。[Quest0.1.0 独立源码发行](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-quest-v0.1.0)；共享源码安装验证，不声称逐组件标签重复运行或 GUI/渲染器/Full。
