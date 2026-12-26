## Why

未来 ARKit / ARCore / WebXR / visionOS 平台绑定需要一份共享的确定性核心与信封契约，避免各宿主各写一套定点状态、能力门控和 JSON 语义。本轮只准备可选纯 Wang 核心与无窗口验收，不接触任何设备、FFI 或原生代码，也不改变默认引擎构建。

## What Changes

- 新增独立可选包 `packages/BlackEngine-AR-XR`（`name = "BlackEngine-AR-XR"`, `version = "0.1.0"`, `entry = "src/Lib.wang"`，无包依赖）。
- `src/Lib.wang`：Q16 定点类型、会话状态机、固定 tick `Step`、射线/平面有限求交、锚点/控制器/立体视口、快照恢复与 `FrameHash`，能力缺失时显式 `platform: feature ... not available`。
- `src/PlatformBridge.wang`：纯 Wang 受限 JSON 信封 `arxr/1` 契约（`CapsFromJson`、`CapsToJson`、`DecodeFrame`、`EncodeFrame`、`CheckEnvelope`），严格校验、无异常、无隐式降级。
- 新增 `tests/Lib.test.wang`（9 项 `@Test`）和 `tests/PlatformBridge.test.wang`（6 项 `@Test`），VM + `--native` 双端通过 `wang check --ownership`。
- 新增无窗口验收脚本 `tools/test-ar-xr.ps1`、包 README / README-CN 与架构文档 `docs/ar-xr.md`。

## Capabilities

### New Capabilities

- `ar-xr-plugin` 提供可选纯 Wang AR/XR 确定性能力抽象与受限 JSON 宿主信封契约。

## Impact

- 仅新增 `packages/BlackEngine-AR-XR/**`、`tools/test-ar-xr.ps1`、`docs/ar-xr.md` 与 `openspec/changes/ar-xr-plugin/**`。
- 不修改 `docs/interface-lock.md`、`tags.csv`、既有引擎、编辑器、玩家或构建清单；默认包不启用 AR/XR。
- 设备与硬件验收（ARKit / ARCore / WebXR / visionOS）明确不在本轮范围且未验证。
