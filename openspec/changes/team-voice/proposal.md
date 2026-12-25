## Why

开黑语音需要一层可跨三平台与 App / 小游戏复用的底层状态与协议核心。把会话状态、房间成员、PTT/VOX、帧信封、抖动缓冲、丢包乱序统计和定点增益放在同一份纯 Wang AOT-ready 库中，可以避免各宿主各写一套不确定逻辑，也避免把麦克风、扬声器或网络访问伪装成引擎能力。

## What Changes

- 新增独立包 `../BlackEngine-TeamVoice`（`entry = "src/Lib.wang"`）：纯 Wang、无第三方依赖、通过 `wang check --ownership`，可在 VM、native 测试和 `build-bin` AOT 下同源码运行。
- 提供确定性 `Session` / `JitterBuffer` 状态机与 `Step(state, dtTicks)`，以 tick 为唯一时间源；固定 336 字节帧信封、int64 Q16 定点增益、有界抖动环 drop-oldest、丢包/乱序/重复统计。
- 提供显式 `AudioBridge` 宿主描述符契约；未注入桥时所有 `Capture` / `Render` 返回 `unsupported: platform audio bridge not bound`，核心绝不伪造麦克风、扬声器或网络音频。
- 暴露 `FEATURE_TEAMVOICE` 宏名供主车道的 `tools/sdk-macros.ps1` 门控（本变更不修改该脚本）。
- 新增无窗口验收脚本 `tools/test-team-voice.ps1` 与架构文档 `docs/team-voice.md`。

## Capabilities

### New Capabilities

- `team-voice` 提供确定性语音核心状态机、固定帧信封、抖动缓冲、定点增益与宿主音频桥契约。

## Impact

- 仅新增 `../BlackEngine-TeamVoice/**`、`tools/test-team-voice.ps1`、`docs/team-voice.md` 与 `openspec/changes/team-voice/**`。
- 不修改 `docs/interface-lock.md` 或任何既有引擎、玩家与编辑器代码；默认包不自动启用语音。
