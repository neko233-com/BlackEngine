# RT / DLSS 能力面（诚实边界）

本文件只记录**已实测的探测能力**与**缺口**，不把"扩展暴露"写成"光线追踪已实现"。

## 1. 只读搜索结论（本机仓库现状）

- BlackEngine 全仓（`src` / `docs` / `tests`，`*.wang` / `*.md`）：**无任何** ray tracing / DLSS / NVAPI / DXR / BLAS / TLAS / raygen 代码。搜索到的 `RTX 2080 SUPER` 只是既有 Vulkan 文档里的硬件型号描述。
- Wang 运行时 FFI（只读 `wang/docs/ffi.md`、`wang/agent-rule/specs/ffi-dllimport/spec.md`）：
  - `ptr.resolve(dll, fn)` 解析 DLL 导出；`ptr.call_i32/i64/ptr/f64/void(fn, ...)` 裸调用。
  - 参数上限：**整型+浮点总数 ≤ 14，浮点 ≤ 8**（checker 校验 fn + 最多 15 个 token）。本探测每次调用最多 4 参，远低于上限。
  - `ptr.to_cstr` 在 native AOT 下**只接受字面量**——本文件所有 DLL 名与函数名均为字面量。
  - 缺库 / 缺符号须显式报错，禁止静默降级。
  - Win64 / Linux x64 / ARM64 三套 ABI 槽位模型有 Rust 单测；仅 Windows x64 双侧实跑通过，其余平台未实跑。
- 可复用的 Vulkan 设备扩展查询：`src/graphics/swapchain.wang::has_device_extension` 已实测 `vkEnumerateDeviceExtensionProperties`，`VkExtensionProperties` 布局为 `extensionName[256]@0 + specVersion@256`，stride **260**。本探测直接复用该布局（不修改 swapchain.wang）。
- 注意：Vulkan 官方入口名是 `vkEnumerateDeviceExtensionProperties`，不存在 `vkGetPhysicalDeviceExtensionProperties`；任务描述中的后者按前者实现。

## 2. 硬件探测真实输出

环境：Windows x64，NVIDIA GeForce RTX 2080 SUPER（Turing），Vulkan 1.4.341 / 驱动 610.88；`vulkan-1.dll` 在场。
命令（本轮实际执行）：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\graphics\rt_probe.wang
& $w test tests\rt_probe.test.wang -j 1 -v
& $w test tests\rt_probe.test.wang -j 1 --native -v
```

实测输出（来自 `real_extension_query` 的 stdout；interpreter 与 native 双侧一致）：

```text
rt-probe device: NVIDIA GeForce RTX 2080 SUPER api=4211029
rt-probe device_count: 1
rt-probe extension_found: VK_KHR_ray_tracing_pipeline,VK_KHR_acceleration_structure,VK_KHR_ray_query
rt-probe error:
```

解释：
- `linked=true` 表示 `vkGetInstanceProcAddr` 可解析，instance / 物理设备枚举走真 FFI。
- `extension_found` 是三条关注扩展中**真正被物理设备暴露**的子集，顺序固定：
  `VK_KHR_ray_tracing_pipeline` → `VK_KHR_acceleration_structure` → `VK_KHR_ray_query`。
- **扩展暴露 ≠ 低开销 RT 管线已实现**。本探测没有创建 BLAS/TLAS、没有 raygen shader、没有 shader binding table、没有 ray trace 命令。

## 3. 分层状态

### [blocked] DLSS 5 接入

- NVIDIA 专有 SDK / 运行时未安装、未授权；仓库内无 NVAPI / DLSS 绑定。
- DLSS 5 依赖更新的 GPU 架构与驱动特性；本机 Turing（RTX 2080 SUPER）不满足最新 DLSS 特性要求。
- Wang FFI 没有 DLSS 入口；即使有 DLL，也没有可用的公开 C ABI 函数可绑定。
- 结论：**不接入、不伪装**。要接入需先具备官方 SDK 授权 + 支持硬件 + Wang 侧绑定，三者当前都不成立。
- 状态：`[blocked]` 专有 SDK 未安装/未授权；图灵卡不满足 DLSS 5 特性；无 FFI 绑定。

### [planned] 纯 Wang RT 管线（BLAS / TLAS / raygen shader）

- 前置：扩展探测确认三条扩展暴露（本文件 §2）。
- 待做：`vkCreateAccelerationStructureKHR` / `vkBuildAccelerationStructuresKHR` 手工布局、TLAS 实例、raygen/miss/closest-hit SPIR-V、Shader Binding Table、`vkCmdTraceRaysKHR`。
- 状态：`[planned]`，**未验证**；当前代码库没有这部分实现。

### [current] 只到"扩展是否暴露"的探测

- `src/graphics/rt_probe.wang`：`probe()` 返回 `RtProbeResult { linked, device_count, extension_found, error }`。
- 无全局可变、无墙钟；每次调用创建并销毁自己的 VkInstance；无窗口 / present / draw，headless-safe。
- 纯逻辑（结果结构、无 loader graceful fail、投影顺序、二次调用一致）可脱离 GPU 测试。
- 状态：**探测已实现**；低开销光线追踪 `[planned]`；DLSS 5 `[blocked]`。

## 4. 验证矩阵

| 项 | 命令 | 状态 |
|---|---|---|
| 语法检查 | `& $w check src\graphics\rt_probe.wang` | 本轮执行，结果见 §5 |
| 解释器套件 | `& $w test tests\rt_probe.test.wang -j 1` | 本轮执行，结果见 §5 |
| native AOT 套件 | `& $w test tests\rt_probe.test.wang -j 1 --native` | 本轮执行，结果见 §5 |
| 全量测试 | 未跑（按要求"不要跑全量"） | 未验证 |

## 5. 本轮命令与结果

```text
check  -> exit 0: ok: 3 module(s), 60 function(s), 8 struct(s)
interpreter -j 1 -> exit 0: running 4 test(s) with 1 thread(s); 4 passed, 0 skipped, 0 failed, 4 total
  probe_twice ... ok (322 ms) / projection ... ok (2 ms)
  real_extension_query ... ok (358 ms) / result_structure ... ok (2 ms)
native -j 1 --native -> exit 0: native: 4 passed, 0 failed, 0 unsupported, 1 file(s)
```

Hardware stdout is identical under interpreter `-v` and native `-v` (see §2). No full-suite run was performed; that remains 未验证 per instruction.