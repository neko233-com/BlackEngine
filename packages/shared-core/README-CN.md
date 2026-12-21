# BlackEngine-SharedCore

[English](README.md) | 简体中文

BlackEngine 引擎、所有平台模块与玩法 Demo 共用的确定性零依赖基础库。纯 Wang、纯整数实现，适配 Hybrid AOT/WangLib 热更与帧同步回放。

## 能力

- **数学工具**：`Clamp`、`LerpInt`、`Approach`、`WrapInt`
- **确定性 RNG**：Park-Miller `NewRng`、`NextInt`、`NextRange`、`NextPermille`、`StateOf`、`RestoreRng`（支持状态保存/恢复用于回放）
- **固定步长时钟**：`NewClock`、`AdvanceMs` 带累加器、死亡螺旋保护与 `DroppedMs`、`AlphaPermille`
- **输入边沿**：`InputMap` 的 `SetAction`、`Pressed`、`Held`、`Released`、`EndInputFrame`，触摸/键盘/手柄后端共用
- **事件总线**：`On`、`Off`、`Emit`、`Drain`，按订阅主题做确定性 FIFO 投递
- **版本化存档信封**：`SealEnvelope`、`VerifyEnvelope`、`EnvelopeVersion`、`EnvelopePayload`（`BESC1|version|len|sha256|payload`）

## 测试

```bash
wang test tests/SharedCore.test.wang
wang test --native tests/SharedCore.test.wang
```

当前结果：VM 与 native 模式 6/6 全部通过。

## 使用

已 vendoring 到 BlackEngine 的 `packages/shared-core`，并作为共享能力接入全部 8 个平台模块。
