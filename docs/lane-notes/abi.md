# PLATFORM lane notes — be.platform 抽象层 ABI 决策记录

本车道交付跨平台抽象层 `be.platform`：单一接口 + 多后端文件 + 注册表分发。只读
`src/core/*`、`src/render/*`，不修改；不接触 `src/ui/*`、`src/main.wang`。

## 交付文件

- `src/platform/platform.wang` — 冻结接口：类型、状态码、注册表、`platform_open` /
  `platform_close` / `present` / `poll_events` / `caps` / `platform_status`。
- `src/platform/backend_soft.wang` — 唯一可运行后端：软件光栅路径包装。
- `src/platform/backend_windows.wang` — D3D12 目标，`[blocked]`。
- `src/platform/backend_android.wang` — Vulkan 目标，`[blocked]`。
- `src/platform/backend_ios.wang` — Metal 目标，`[blocked]`。
- `src/platform/backend_web.wang` — WebGPU 目标，`[partial]`（仅 wasm 软件路径）。
- `src/platform/backend_wechat.wang` — 微信小游戏，`[planned]`。
- `src/platform/backend_switch.wang` — NX 骨架，`[blocked]`。
- `src/demo_platform.wang` — 遍历全部后端打印能力表/错误；`soft` 渲染一帧落 PNG。
- `tests/platform_backends.test.wang` — 11 个断言：未实现后端必须带回预期错误文本，`soft` 成功。
- `docs/platforms.md` — 平台 × 能力矩阵与三列证据。

## 冻结接口（`src/platform/platform.wang`）

### 类型

```wang
class Capabilities {
    max_texture: int64;
    compute: bool;
    rt_shadow: bool;
    present_mode: string;
    software: bool;
    has_gpu: bool;
    has_window: bool;
    has_input: bool;
}

class PlatformOpts { title: string; w: int64; h: int64; }

class PlatformResult {
    ok: bool;
    code: string;      // "ok" | "partial" | "planned" | "blocked" | "error"
    error: string;     // 成功为 ""；失败为显式错误文本
    caps: Capabilities;
}

class PlatformEvent { kind: string; x: int64; y: int64; }
```

### 公开函数

- `platform_names() -> List<string>` — 稳定顺序：soft, d3d12, vulkan, metal, webgpu, wechat, switch。
- `platform_status(name) -> string` — `implemented` | `partial` | `planned` | `blocked: <reason>`。
- `caps(name) -> Capabilities` — 不打开后端即可查能力表。
- `platform_open(name, opts) -> PlatformResult` — 打开后端；失败必须带回显式错误，不得降级。
- `platform_close() -> PlatformResult` — 释放后端（本轮无状态，见决策 4）。
- `present(framebuffer: Image) -> PlatformResult` — 提交一帧；帧缓冲由调用方持有。
- `poll_events() -> List<PlatformEvent>` — 抽取事件；无头面后端恒空表。

### 后端文件统一签名

每个 `backend_*.wang` 导出同一组函数，供注册表分发：

```wang
backend_id() -> string
backend_status() -> string
backend_error() -> string
backend_caps() -> Capabilities
open(opts: PlatformOpts) -> PlatformResult
close() -> PlatformResult
present(framebuffer: Image) -> PlatformResult
poll_events() -> List<PlatformEvent>
```

## 决策记录

### 1. Wang 无 trait/interface：用同签名多文件 + 注册表分发

Wang 没有 `trait` / `impl` / `enum`，也没有接口类型。"GpuBackend / WindowBackend /
InputBackend 抽象" 落地为三个能力维度（`has_gpu` / `has_window` / `has_input`）加在同一个
平台后端上，而不是三个独立对象类型。各后端文件导出同一组函数；`platform.wang` 按名字分发。
新增后端只需补一个 `backend_*.wang` 并在 `platform_names()` 与分发分支登记。

### 2. 结构化结果代替异常

Wang 没有 `throw` 关键字（见语言关键字表）。后端失败不抛异常，而是返回
`PlatformResult { ok: false, code: <label>, error: <文本>, caps: <能力表> }`。测试断言
`ok=false` 且错误文本含预期片段；错误文本是接口的一部分，改动前先查测试与 `docs/platforms.md`。

### 3. 真 GPU 后端本轮全部 `[blocked]` / `[partial]` / `[planned]`

现状（以解释器语义与 AOT 代码生成为准）：

- `extern fn` 只在解释器经 `Host::call_extern` 绑定；AOT 代码生成遇到 extern 显式报错。
- 没有通用 FFI / 动态加载原生 DLL 的机制（2.0 规划）。
- android / iOS / macOS 交叉编译器在本机 `wang targets` 全部缺失。

因此 d3d12 / vulkan / metal 无法在本轮绑定原生库；webgpu 缺 wasm 宿主 GPU 桥；wechat 缺
adapter；switch 缺 NDA SDK。这些后端只给接口骨架与能力表，open 显式报错。谁把它们写成"已支持"
即交付失败。软件回退将来若实现，必须单独立名 `soft`，不得冒充 GPU 后端。

### 4. 本层无跨调用会话状态（native AOT 实测约束）

Cranelift native AOT 本轮不持久化可变全局状态，本机实测：

- 顶层 `var` 全局：编译期直接拒绝（`AOT does not support mutable (var) globals yet`）。
- 顶层 `let` 持有可变对象：字段改动与 `List.push` 不跨函数调用持久化（全局初始化表达式在每次
  读取时重新求值，后端拿到的是新值）。

所以 `be.platform` 本轮是**无状态**的：`open` 校验请求参数，`present` 校验传入帧缓冲，
`close` 为空释放；会话/表面句柄由调用方在局部持有。跨帧的后端会话、表面缓存、事件队列属于
后续 AOT 全局槽位能力落地后的工作（见未做项）。

### 5. 与 `src/render/backend.wang` 的关系

render 车道的注册表（`soft | d3d12 | vulkan | metal | webgpu`）是渲染后端选择；本层在其上
扩展出 `wechat`、`switch`，并把"成功码 / 错误文本 / 能力表"结构化。本层只读
`render/pipeline.wang` 对接软件光栅，不改 render 车道任何文件。两套注册表并存，命名对齐；
后续集成时由 integrator 收敛为一处。

## 未做项（non-goals，本轮不写成已支持）

- **[blocked] 原生窗口与事件循环**：无窗口创建、无消息泵；`poll_events` 恒空。
- **[blocked] GPU 交换链 / 命令队列**：D3D12 / Vulkan / Metal / WebGPU 均无设备绑定。
- **[blocked] Compute 着色器通道**：`compute=false`。
- **[blocked] GPU 阴影渲染目标**：现有阴影是 CPU 深度通道，不是 GPU RT；`rt_shadow=false`。
- **[planned] 输入设备会话**：指针 / 键盘 / 手柄状态追踪未实现；`PlatformEvent` 仅预留形状。
- **[planned] 后端会话状态**：表面句柄、帧缓存、事件队列跨调用保留，依赖 AOT 全局槽位落地。
- **[planned] wasm 宿主桥**：WebGPU 适配器 / 交换链 / 输入绑定的浏览器侧胶水未做。
- **[planned] 微信小游戏 adapter**：canvas / 触摸 / 启动流程适配层未做。
- **[blocked] Switch (NX)**：NDA SDK 头文件、库、工具链在公开仓库不可得，仅骨架。
- **[planned] 插件化后端加载**：后端经 `extern` / 动态库挂载的通道未落地。

## 已知跨车道观察（非本车道修复）

- **大帧 PNG 编码在 native AOT 下退化**：`src/core/png.wang` 的 XOR 查找表是全局缓存，受决策 4
  的 AOT 全局限制，缓存不持久化，CRC 阶段按字节重建表，大帧 IDAT 下耗时急剧上升。本车道 demo
  验证帧取 128×96，保证 native 产物快速落盘；编码器修复属 core/png.wang 车道。
- **AOT 全局可变状态**：见决策 4；待 wang 运行时提供全局槽位数组与一次性初始化降低后，本层可
  升级为持有会话的有状态后端。

## 验证记录（本机实跑）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\platform\platform.wang
& $w check src\demo_platform.wang
& $w test . -j 4
& $w build-bin src\demo_platform.wang --backend native --no-plugins -o build\demo-platform
.\build\demo-platform\blackengine.exe
```

- check：platform 8 文件 + demo 全部 `ok`。
- 测试套件：`result: 49 passed, 0 skipped, 0 failed, 49 total`（本车道 11 用例）。
- native 产物：7 后端逐一输出；`soft` 渲染 128×96 一帧并落
  `build/shots/platform-soft.png`（PNG 签名 `137 80 78 71`），退出码 0。

## 边界

- 只写本文件清单内路径；未改 `src/core/*`、`src/render/*`、`src/ui/*`、`src/main.wang`、
  `docs/interface-lock.md`。
- 未执行 git commit / push，未新增 CI。
