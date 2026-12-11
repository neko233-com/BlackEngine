# RenderDoc 集成边界（诚实状态）

本文件只记录**实测事实、当前能力与缺口**。不把'预期调用序列'写成'已接入真实 GPU 捕获'。
本机实测：`renderdoc.dll` / `renderdoccmd.exe` / `qrenderdoc.exe` 全部 MISSING，无 RenderDoc 安装目录。

## 1. 只读确认：Wang FFI 能做什么、不能做什么

参考（只读）：`src/graphics/vulkan.wang`、`src/graphics/gpu_*.wang`、`wang/docs/ffi.md`、`wang/docs/stdlib.md`。

| 能力 | 结论 | 证据 |
|---|---|---|
| 解析 DLL 导出函数指针 | 有：`Ptr.Resolve(dll, fn)`；`Ptr.CallI32 / I64 / Ptr / F64 / Void(fn, ...)` 裸调用 | `vulkan.wang` 用 `Ptr.Resolve("vulkan-1.dll", "vkGetInstanceProcAddr")` + `Ptr.CallPtr` |
| 手工布局结构体 | 有：`Ptr.Alloc / Add / StoreI32 / StorePtr / LoadPtr / ReadCstr`；出参用 `ptr` 缓冲 | `vulkan.wang` 用 `Ptr.StoreI32` 填结构、`Ptr.LoadPtr` 取返回句柄 |
| DLL / 符号名 | native AOT 下 `Ptr.ToCstr` **只接受字面量** | `ffi.md` §3；本模块所有名字均为字面量 |
| 裸调用参数上限 | 整型+浮点 ≤ 14，浮点 ≤ 8，checker 越界编译期拒绝 | `ffi.md` §5 |
| 结构体按值传参/返回 | **不支持**（显式拒绝项） | `ffi.md` §6 |
| Wang 闭包 → C 回调地址 | **不支持**（当前无转换入口，显式拒绝项） | `ffi.md` §6 |
| 变参函数 | **不支持** | `ffi.md` §6 |
| 缺库时的安全探测 | **做不到**：`Ptr.Resolve` 缺库直接 hard fail，退出码 1 | 本轮实测：`Ptr.Resolve("renderdoc.dll", "RENDERDOC_GetAPI")` → `error: runtime error: ffi: cannot open library "renderdoc.dll": 找不到指定的模块。 (os error 126)` |
| 文件系统探测 DLL | native AOT **不支持** | 本轮实测：`wang build-bin ... --backend native` → `native AOT backend failed: AOT does not support builtin Fs.Exists yet`；`physics_debug.wang` 头部注释亦记录 'no Fs.Exists' |

### 真实接入的形态（缺的部件）

官方 in-app API 不是静态链接：运行时加载 `renderdoc.dll` → 取导出 `RENDERDOC_GetAPI` →
调用 `RENDERDOC_GetAPI(version, void** outAPIPointers)` 得到一张**版本化函数指针表**，再从表里取
`SetCaptureFilePathTemplate(const char*)` / `StartFrameCapture(void*, void*)` / `EndFrameCapture(void*, void*)`
等函数指针。公开头文件 `renderdoc_app.h` 的枚举为
`eRENDERDOC_API_Version_1_0_0 = 10000` … `eRENDERDOC_API_Version_1_6_0 = 10600`，更新头文件含 `1_7_0`。
**不存在名为 'v2023+' 的官方枚举**；所谓 v2023+ 只能理解为'较新头文件'，具体版本必须以本机安装的
`renderdoc_app.h` 为准 —— **未验证**。

缺口逐项：

1. **[blocked] RenderDoc 未安装**：无 DLL、无命令行工具、无安装目录；真 FFI 解析会 hard fail。
2. **[blocked] API 函数指针表绑定未实现**：表内偏移随 API 版本变化，必须按确切头文件逐槽手工
   `Ptr.LoadPtr(Ptr.Add(table, offset))`；猜偏移会崩，本模块不做。
3. **[blocked] 结构体按值传参不可用**：`CaptureOptions` / `SetCaptureOptions` 一类 API 触碰 Wang FFI 明令拒绝的传值形状；基础 Start/End 只需两个指针，理论可行但**未验证**（无 DLL）。
4. **[blocked] C 回调桥缺失**：Wang 无法把函数/闭包转成 C 回调地址；需要回调的 API 无法接线。
5. **[blocked] 动态路径模板**：native AOT 的 `Ptr.ToCstr` 只吃字面量，`build/shots/...` 这类运行时拼出的模板路径无法直接传入；需另行设计固定字面量或 UTF-8 缓冲方案，**未验证**。
6. **未验证**：函数表槽位顺序、`EndFrameCapture` 返回值语义（不同版本为 bool / uint32_t）、注入方式（qrenderdoc / renderdoccmd / 全局 hook）在本机没有任何可执行验证。

## 2. 当前能做什么

### 能力探测

`src/graphics/renderdoc_probe.wang` 公开 API（全 PascalCase）：

- `RenderDocEvidence { DllFound, SymbolFound, ApiTableBound, CallbackBridgeReady }`：外部事实注入容器。
- `RenderDocCapability { DllFound, ApiReady, Status, Error }`：能力快照。`ApiReady` **恒为 false**（没有任何真实 FFI 调用路径），`Status` 恒为 `'blocked'`。
- `RenderDocMissingEvidence()`：全 false，对应本机实测。
- `RenderDocBlockedError()`：稳定错误串，测试按全等校验。
- `RenderDocDetect(evidence)`：纯判定；四种事实组合给四种明确错误，均 blocked。
- `RenderDocProbe()`：零 I/O / 零 FFI / 零墙钟 / 零随机，返回本机 blocked 快照。
- 探测为何不用真 FFI：`Ptr.Resolve` 缺库退出 1，`Fs.Exists` AOT 不支持（见 §1）。因此 dll_found=false 是**本机实测事实的显式注入**，不是假装动态探测成功。

### 门面（全部拒绝，无静默成功）

`RenderDocMarkFrame(cap, label)` / `RenderDocStartCapture(cap, device, window)` / `RenderDocEndCapture(cap, device, window)` / `RenderDocSetTemplate(cap, path)` → `RenderDocCallResult { Ok, Status, Error, Command }`。
当前构建恒 `Ok=false` / `Status='blocked'` / `Error=RenderDocBlockedError()`；`Command` 是**预期文本**，不是已发出的调用。

- `RenderDocMarkFrame` 特别说明：RenderDoc in-app API **没有 MarkFrame 符号**。该门面只是引擎侧确定性标记，文本里显式标注 `[engine-side marker; no RenderDoc symbol]`。
- `RenderDocStartCapture / EndCapture` 的 device/window 用 `int64` 句柄，`0` = 默认/NULL；当前不做任何 FFI，句柄不参与真实调用。

### 预期调用序列（纯 Wang、确定性、双跑一致）

- `RenderDocSequenceOptions { SetTemplate, MarkFrame, CaptureFrame }` + `RenderDocSequenceOptionsDefault()`
- `RenderDocExpectedSequence(opt) -> List<string>`：固定顺序 `Resolve → RENDERDOC_GetAPI → [SetTemplate] → [MarkFrame] → [StartFrameCapture] → draw_frame → [EndFrameCapture]`
- `RenderDocSequenceText(steps)`：自写拼接（不用 `List.Join`，AOT 不支持）。
- `RenderDocSequenceLookup(steps, index)`：越界返回 `Status='rejected'` + 明确错误串，不抛异常、不返回空串。
- 序列里的 `eRENDERDOC_API_Version_1_6_0` 是公开头文件查到的版本占位，**不是本机已验证版本**。

### 错误边界

- 缺库 / 缺符号 / 缺绑定 / '事实齐全但代码未实现' 四类原因分别给不同错误串，全部 `blocked`。
- 任何门面都不返回 `Ok=true`，任何情况下都不静默成功。
- 未验证的事一律写 `未验证`，不写成'已支持'。

## 3. 如何补工具后验证

前置：安装 RenderDoc，确保 `renderdoc.dll` 在进程可加载路径（或由 qrenderdoc / renderdoccmd 注入），并取得本机对应版本的 `renderdoc_app.h`。然后按顺序：

1. **确认 DLL 可见**（不要在缺库时调用 `Ptr.Resolve`，会退出 1）：
   ```powershell
   Get-Command renderdoc.dll,renderdoccmd.exe,qrenderdoc.exe | Format-Table
   ```
2. **确认版本与槽位**：读本机 `renderdoc_app.h` 的 `eRENDERDOC_API_Version_*` 与 `RENDERDOC_API_1_6_0 / 1_7_0` 结构体字段顺序；把序列里的版本占位改成实际值。
3. **接 FFI 绑定**（新车道，改 `src/graphics/renderdoc_probe.wang` 之前先更新 `docs/interface-lock.md` 签名）：`Ptr.Resolve` 取 `RENDERDOC_GetAPI` → `Ptr.CallI32` 传版本与 `void**` 出参槽 → `Ptr.LoadPtr` 读表 → 按已核对偏移取函数指针 → `Ptr.CallVoid / CallI32` 调用。
4. **跑本模块双端套件**：
   ```powershell
   $w = 'C:/Users/14170/Desktop/Code/neko233-Projects/wang/target/debug/wang.exe'
   & $w check src/graphics/renderdoc_probe.wang
   & $w test tests/renderdoc_probe.test.wang -j 1 -v
   & $w test tests/renderdoc_probe.test.wang -j 1 --native -v
   ```
   接线后必须新增真 FFI 测试：双跑 `capability` 一致、`StartFrameCapture → draw → EndFrameCapture` 返回码、落盘 `*.rdc`、用 qrenderdoc 打开确认有 GPU 捕获内容；缺任一项都仍写 `[blocked]`。
5. **出图/捕获验收**：PNG 与 `frame_hash` 仍由软件回放车道负责；真捕获以 `.rdc` 文件存在 + qrenderdoc 可打开 + 渲染事件树非空为准。

## 4. 与 Frame Debugger 车道的分工

| 车道 | 目标 | 输出 | 当前状态 |
|---|---|---|---|
| Frame Debugger（软件回放） | 用纯 Wang 重放 draw call / 状态机，产出 PNG、`frame_hash`、逐步检查 | 确定性图片与哈希；无 GPU 驱动依赖 | 与本模块独立；本模块不修改、不声称其状态 |
| RenderDoc（本模块） | 真 GPU 帧捕获、GPU 事件树、shader/资源检查 | `.rdc` 捕获文件，由 qrenderdoc 打开 | `[blocked]`：无 RenderDoc / DLL / 绑定 / 回调桥 |

两者互补：软件回放回答'引擎提交的指令是否符合预期'，RenderDoc 回答'GPU 实际执行了什么'。本模块只提供探测、确定性调用序列与拒绝边界，**不替代** Frame Debugger，也不把软件回放结果伪装成 GPU 捕获。

## 5. 本轮验证矩阵

| 项 | 命令 | 结果 |
|---|---|---|
| 语法检查 | `wang check src/graphics/renderdoc_probe.wang` | exit 0：`ok: 1 module(s), 13 function(s), 4 struct(s)` |
| 解释器套件 | `wang test tests/renderdoc_probe.test.wang -j 1 -v` | exit 0：`5 passed, 0 skipped, 0 failed, 5 total` |
| native 套件 | `wang test tests/renderdoc_probe.test.wang -j 1 --native -v` | exit 0：`native: 5 passed, 0 failed, 0 unsupported, 1 file(s)` |
| 缺库 hard fail 实测 | scratch：`Ptr.Resolve("renderdoc.dll", "RENDERDOC_GetAPI")` | exit 1，`os error 126`（见 §1） |
| Fs.Exists AOT 实测 | scratch：`wang build-bin ... --backend native` | exit 1：`AOT does not support builtin Fs.Exists yet` |
| 双端 stdout 证据 | 两套件的 `-v` 输出 | `renderdoc facade rejects: 4` / `renderdoc out-of-range rejects: 2` / `renderdoc sequence steps: 7` / `renderdoc sequence minimal steps: 3`，两端一致 |
| 全量测试 | 未跑（按要求'不要跑全量'） | 未验证 |
| 真 GPU 捕获 | 无 RenderDoc 安装 / DLL | `[blocked]`，未验证 |
