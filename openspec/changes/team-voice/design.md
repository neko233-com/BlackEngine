## Architecture

六层单入口纯 Wang 包，无第三方依赖，无平台内建：

1. `src/Const.wang`：协议与定点常量，导出 `FEATURE_TEAMVOICE = "FEATURE_TEAMVOICE"`。
2. `src/Frame.wang`：`FramePacket`、`CopyPacket`/`EmptyPacket`/`CopyBytes`、336 字节帧打包与解包、Q16 定点 PCM16 增益。
3. `src/Types.wang`：`Member`、`BridgeResult`、`AudioBridge` 描述符、带方法的 `JitterBuffer` 有界环。
4. `src/Session.wang`：带方法的 `Session` 与 `NewSession`；全部状态变更经类方法修改 `self`，满足严格所有权。
5. `src/Bridge.wang`：桥接门面与明确 `unsupported` 文案。
6. `src/Lib.wang`：包入口与统一转发 API。

### 严格所有权与 AOT

当前 Wang 编译器的 `--ownership` 默认拒绝通过只读形参写入任意对象，`var` / `take` 形参又只支持纯标量/字符串类且禁止在带注解函数与方法上使用。因此把全部可变状态集中在带方法的 `Session` 与 `JitterBuffer` 类上；跨容器返回时显式复制值（`CopyPacket` / `CopyMember` / `CopyBytes`），宿主桥描述符只保存可复制的标量字段。无顶层 `var`，无位运算、match、enum、trait、null、try/catch、if-表达式或解释器专属内建；`@Version("1")` 置于导入之后且只附加在首个无显式所有权修饰的函数上。

### 时钟与确定性

`Session.Step(dtTicks)` 是唯一时间源：推进 `Tick`、处理 joining/leaving 超时与 VOX hold 到期，再驱动 `JitterBuffer.Step(dtTicks)` 播放时钟。不读墙钟、不读随机源、不访问设备。成员列表按插入序保存，抖动槽按 Seq 升序，事件日志有界（64 条），丢包单次计数封顶 64；相同输入序列得到相同统计与输出帧。

### 宿主桥接

`AudioBridge` 只是含 `Ready`、`Name`、`CaptureHandle`、`RenderHandle`、`SampleRateHz` 的描述符，核心不解引用句柄。未绑定时 `Capture`/`Render` 返回 `Supported=false, Code=0, Message="unsupported: platform audio bridge not bound"`。宿主绑定描述符后自行采集/渲染真实 PCM，核心仅提供 `BuildOutboundFrame`（增益 + 序号 + tick 时间戳）和 `PrepareRender`（按成员增益处理后的待渲染 PCM），返回 `Supported=true, Code=3, Message="host_bridge_active: platform host owns capture/render"` 且帧计数保持 0，明确不伪造设备行为。

### 验证策略

`tools/test-team-voice.ps1` 用 `Get-Wang` 解析当前 Release 编译器，逐个执行 `check --ownership`，运行 VM `@Test` 与 `wang test --strict --native`，再用 `Invoke-BeBuildBin` 编译 `tests/Harness.wang` 并对照 VM 与原生 AOT 的确定性单行输出；失败输出单行 JSON 并返回非零退出码。不打开 GUI 窗口，不触碰麦克风或网络。
