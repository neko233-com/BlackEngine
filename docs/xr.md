# BlackEngine-XR 架构与状态

`packages/BlackEngine-XR` 是**可选**纯 Wang 插件，版本 `0.1.0`，入口 `src/Lib.wang`，无包依赖。目标是在未来真实设备绑定落地前固定确定性状态、能力门控与 JSON 信封契约，避免各宿主分叉出各自的 XR 语义。

## 边界

- 仅纯 Wang；无 FFI、无 `ptr`、无原生设备代码、无凭据、无墙钟、无随机源。
- 不参与默认引擎构建，不做运行时自动探测或能力自动选择，不静默降级。
- 请求 `FeatureCaps` 中不存在的能力返回 `false` 并设置 `LastError = "platform: feature <name> not available"`。`Start(s)` 只使用显式的 CPU-only 默认能力（`hitTest=true`，其余全 false）；设备能力必须由调用方通过 `StartWithCaps` 显式声明。

## 模块

AR 是 XR 的子集，因此统一为一个 `BlackEngine-XR` 包，由显式能力档位区分场景：`CapsAr()`（平面/命中/锚点/透视/深度）、`CapsVr()`（立体/手柄/手部追踪/深度）、`CapsMr()`（全开）。无自动推断；未声明的能力返回 `platform: feature <name> not available`。

1. `src/Lib.wang`：Q16 定点（1.0 = 65536，坐标上限 ±1000 m）类型与 `Session` 状态机；`Step(s, dt_ticks)` 为唯一时间源（跟踪置信度 Q16 平滑、平面/锚点过期），`HitTest` 为带轴对齐有限包围盒的射线/平面求交并按稳定 id 顺序确定最近命中，`EyeViews` 由头部位姿与 IPD 生成严格对称的左/中/右视口参数，`Snapshot`/`Restore` 与 `FrameHash` 提供确定性序列化与摘要。
2. `src/PlatformBridge.wang`：纯 Wang JSON 信封 `xr/1`（以及快照 `xr-snapshot/1` 仅用于 `Snapshot`/`Restore`），由 `jsonwire` 受限扫描（32768 字节、深度 8、4096 token）加严格 schema 校验实现；`CapsFromJson`/`CapsToJson`/`DecodeFrame`/`EncodeFrame`/`CheckEnvelope` 不抛异常，不做隐式浮点转换。

## 宿主接入契约（未来）

宿主需自行取得设备权限与原生会话，将能力、位姿、平面、锚点与控制器状态编码为 `xr/1` 后调用 `DecodeFrame`。核心仅消费已校验状态；传感器采集、渲染合成、权限、证书与设备生命周期归宿主所有。未注入真实平台绑定时，核心不会伪造轨迹、平面或输入。

## 无窗口验收

```powershell
pwsh -NoProfile -File ./tools/test-xr.ps1
```

脚本通过 `Get-Wang` 解析当前 Wang Release 编译器，对 4 个 Wang 文件逐一执行 `check --ownership`，并运行 VM 与 `--native` 的 16 项 `@Test`，失败输出单行 JSON 并返回非零退出码。

## 明确未验证（不得视为已支持）

- ARKit（iOS / visionOS）设备与模拟器：未验证。
- ARCore（Android）设备与模拟器：未验证。
- WebXR（浏览器与小游戏宿主）：未验证。
- visionOS 原生手势/眼动/透视：未验证。
- 任何 FFI / 原生桥、真机帧率、SLAM 精度、权限与发布签名：未实现且未验证。

OpenSpec：`openspec/changes/xr-plugin/`。
