## Architecture

两模块单入口纯 Wang 可选包，无第三方依赖，无平台内建，无 FFI：

1. `src/Lib.wang`：Q16 定点（1.0 = 65536，坐标上限 ±1000 m）值类型（`Vec3Q16`、`QuatQ16`、`PoseQ16`、`PlaneQ16`、`Anchor`、`ControllerState`、`ViewEye`、`FeatureCaps`、`HitResult`），显式深拷贝构造器，`Session` 类与顶层转发 API。
2. `src/PlatformBridge.wang`：导入 `Lib.wang`，提供 `arxr/1` 信封的 `CheckEnvelope`、`CapsFromJson`、`CapsToJson`、`DecodeFrame`、`EncodeFrame`。

### 严格所有权与 AOT

`--ownership` 拒绝把只读参数对象直接存入 `self` 或返回含借用引用的记录，因此所有对象字段写入与返回均经 `CopyVec3` / `CopyPose` / `CopyPlane` / `CopyCaps` 等显式深拷贝；可变的 `Session` 状态集中在 `Session` 方法内，顶层函数只做方法转发。无顶层 `var`、`const`、`match`、`enum`、`trait`、`null`、位运算或 `try/catch`；`@Version("1")` 位于 `import` 之后。

### 时间与确定性

`Step(s, dt_ticks)` 是唯一时间源：推进 Tick、处理 starting 超时、Q16 跟踪置信度平滑（`conf += (target - conf) / 8`）、平面与锚点按到期 tick 过期。平面与锚点/控制器按 Id 升序保存，`HitTest` 按最近距离、同距离按 Id 字典序选取，有限包围盒由 `Extent` 半尺寸定义。`EyeViews` 使用旋转后的半 IPD 偏移并对称加减，保证 `left + right == 2 * center`。`Snapshot`/`FrameHash` 产生规范 JSON 与确定性摘要。

### 能力门控与显式错误

所有依赖设备能力的入口先检查 `FeatureCaps`，缺失时设置 `LastError = "platform: feature <name> not available"` 并返回 `false`（`HitTest` 返回 `Hit=false` 且 `Error` 同文案）。`Start(s)` 仅使用显式 CPU-only 默认能力 `hitTest=true`，不做能力自动探测；其余能力必须由 `StartWithCaps` 显式声明。`DecodeFrame` 对非空平面/锚点/控制器载荷逐项核对齐宿主会话能力，并在全部校验通过后才原子写入，无部分状态。

### JSON 信封契约

`arxr/1` 对象包含 `format`、`tick`、`caps`、`confidenceQ16`、`pose`、`planes`、`anchors`、`controllers`。校验基于 stdlib `jsonwire` 受限扫描（32768 字节、深度 8、4096 token），随后用所有权安全的 `Reader` 逐 token 严格验证：必填键齐全、禁止重复/未知键、仅整数 Q16（拒绝浮点/指数/越界）、数组上限、Id 严格升序与非退化法线/合法四元数。验证通过后 `Json.Parse` 解出类型化值，绝不抛异常或静默回退。

### 验证策略

`tools/test-ar-xr.ps1` 通过 `Get-Wang` 解析当前 Release 编译器，对 4 个 Wang 文件执行 `check --ownership`，运行 15 项 `@Test` 的 VM 与 `--native` 套件，任一失败输出单行 JSON 并非零退出。硬件目标不在此轮验收范围。
