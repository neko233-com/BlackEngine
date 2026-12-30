# BlackEngine-XR

可选的纯 Wang XR 能力抽象包，为未来平台绑定提供确定性核心。它不是设备运行时：无 FFI、无原生平台代码、无传感器、无墙钟、无随机源、无运行时自动选择、无静默降级。

- `src/Lib.wang`：Q16 定点确定性类型（`Vec3Q16`、`QuatQ16`、`PoseQ16`、`PlaneQ16`、`Anchor`、`ControllerState`、`ViewEye`、`FeatureCaps`、`HitResult`）、`Session` 状态机（`idle -> starting -> running <-> paused -> stopped`）、固定 tick `Step`、按能力门控的平面/锚点/控制器/射线检测/立体视口操作、规范快照恢复与确定性 `FrameHash`。
- `src/PlatformBridge.wang`：面向未来 ARKit / ARCore / WebXR / visionOS 宿主的受限 JSON 信封契约（`xr/1`）：`CapsFromJson`、`CapsToJson`、`DecodeFrame`、`EncodeFrame`、`CheckEnvelope`。严格校验拒绝重复/未知/缺失字段、浮点、越界 Q16 整数、未排序 id 与非法位姿，给出明确原因。
- 缺失能力返回 `false` 并带 `platform: feature <name> not available`，不构造任何回退路径。
- 帧应用前先核对发送方声明和本地能力。过期平面、锚点或不受支持的载荷被拒绝时，位姿、tick 和追踪对象保持原值。快照恢复只接收 `xr-snapshot/1`。

无窗口验收（不打开 GUI、不访问设备）：使用已独立核验的官方 Wang 1.0.11（Mac ARM64、CWANG=0），所有权严格检查零诊断；两个测试文件共 17 个原有用例，Source、WBC、Native 各全部通过（51 次执行，无跳过、失败或不支持）。本次只迁移规范 import 别名，不改变 XR 协议和逻辑。引擎声明是计划中的 BlackEngine 0.5.0 最低版本要求，不代表完整引擎或未来版本已经验收。

在本包根目录使用已核验的官方编译器执行：

```sh
CWANG=0 wang check . --ownership
CWANG=0 wang test tests --strict -j 1 --result-json
CWANG=0 wang test tests --wbc --strict -j 1 --result-json
CWANG=0 wang test tests --native --strict -j 1
```

架构与明确未验证的硬件目标见 [docs/xr.md](../../docs/xr.md)。
