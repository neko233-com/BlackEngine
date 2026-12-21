# BlackEngine-Dialog

[English](README.md) | **中文**

BlackEngine 对话框运行时：从打字机、等待、条件选项到结束的展示状态机。支持自动推进、跳过/结算、历史回放、变量条件、事件队列与生命周期监听器。

属于 `BlackEngine-*` 游戏引擎专属库家族。资源校验依赖 `wang-json`（`wjson`）。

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
│   ├── Resources.wang    # 资源校验（wjson）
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
