# BlackEngine-Dialog

[English](README.md) | **中文**

BlackEngine 对话框运行时：从打字机、等待、条件选项到结束的展示状态机。支持自动推进、跳过/结算、历史回放、变量条件、事件队列与生命周期监听器。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 状态 `STATE_IDLE`、`STATE_TYPING`、`STATE_WAIT`、`STATE_CHOICE`、`STATE_ENDED`
- 可配置每秒字符数的打字机（`SetSpeed`、逐行 `SetLineSpeed`），中文按字符切片
- 图式对话脚本 API：`PushLine`、`SetNext`、`AddChoice`、`ClearQueue`
- 自动推进（`SetAuto`）与跳过/结算（`CompleteTyping`、`Settle`）
- 基于变量的条件选项（`SetVar`、`EvalCondition`）
- 历史回放（`HistoryCount`、`HistoryAt`）与已读记录（`HasRecord`）
- `Update(dt)` 计时驱动、`DrainEvents`、`Listener` 回调

## 目录结构

```
BlackEngine-Dialog/
├── wang.toml
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # 资源校验（WangJson）
│   └── resources/        # 库默认资源
│       ├── manifest.json
└── tests/
    ├── Dialog.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试使用的夹具资源
```

## API 概览

- `New`、`Start(box, lineId)`、`Advance`、`CompleteTyping`、`Settle`、`Choose(box, visibleIndex)`
- `CurrentLine`、`VisibleText`、`CurrentChoices`、`IsActive`、`IsTyping`、`IsWaiting`、`IsChoosing`
- `PushLine`、`SetNext`、`AddChoice`、`SetVar`、`GetVar`、`EvalCondition`
- `Listener`：`OnLineStart`、`OnChar`、`OnLineComplete`、`OnChoice`、`OnEnd`

完整签名与类字段见 `src/Lib.wang`。

## 资源说明

`src/resources/manifest.json` 与 `src/resources/default-dialog.json`。测试夹具独立放在 `tests/resources/sample-dialog.json`。

## 构建与测试

```bash
# VM 测试
wang test tests/Dialog.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# native 测试
wang test --native tests/Dialog.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

需要 Wang CLI（`wang`），并会拉取 `https://github.com/neko233-com/wang-json` 依赖（tag `v0.1.0`）。

## 许可证

见 `LICENSE`。

## 本次源码验证范围

Wang1.0.11 Mac ARM64 CWANG=0 所有权严格检查零诊断（58 函数/1 模块），原有 7 个用例分别在 Source/WBC/native 三种模式全部通过，保留资源 JSON、字符串与断言。`WangJson` 采用实际 v3 锁定分支 `773cb30ac82968053c8108b3193bffce6f522b84`，离线锁不变。四库聚合源码凭据 `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`。独立安装依赖图待验证，不代表 GUI/渲染器/Full。
