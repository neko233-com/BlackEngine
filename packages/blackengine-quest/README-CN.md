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

Wang1.0.11 Mac ARM64 CWANG=0 所有权严格检查零诊断（140 函数/4 模块），原有 4 个用例分别在 Source/WBC/native 三种模式全部通过，保留资源 JSON、字符串与断言。`WangJson` 采用实际 v3 锁定分支 `773cb30ac82968053c8108b3193bffce6f522b84`，离线锁不变。四库聚合源码凭据 `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`。独立安装依赖图待验证，不代表 GUI/渲染器/Full。
