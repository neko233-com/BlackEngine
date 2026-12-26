# Web（wasm）历史软件帧缓冲记录

> 本页后续记录是 2026-12-10 的 wasm 软件帧缓冲实验，不是当前 BlackEngine Web Player 状态。当前项目 Web/Android gameplay 使用 Wang Wasm ABI v2、WebGPU/WebGL2 renderer 和持久 VM 会话；见 [Player 文档](players.md) 与 [Android WebView Player](android-webview-player.md)。

> **执行口径**：wasm 产物只服务 web（浏览器）目标，是实验性单帧校验路径，不可实时；
> Windows / Android / iOS / Switch / 微信等其他平台均走原生执行，不经 wasm。

**结论：软件帧缓冲已闭环 `[working]`；WebGPU / canvas present / 输入仍 `[blocked]`。** 本轮 wasm 运行时已经能把同一场景渲染成一帧并产出 `frame_hash`，且 **320×180 帧哈希与 native AOT 逐位一致**。下面三段为 2026-12-10 本机（Windows x64，wang 1.0.0 debug 构建）实跑原文。

用户口径里的"web 直接原生是 WebGPU"本轮**仍未实现**：wasm 侧既没有宿主 GPU 适配器/交换链桥，也没有 canvas present 通道、没有输入事件绑定；本车道把 web 的真实边界测出来并写死。

## 1. 本轮改动

**引擎侧（BlackEngine）core 与 fs 解耦：**
- `src/core/Image.wang`、`src/core/Png.wang` 改为**纯内存**：只管帧缓冲与 PNG 字节编码，不再 `import fs`、不碰文件系统。
- 落盘函数 `save_png` / `save_ppm` / PNG 写盘逻辑移到新文件 `src/core/ImageIo.wang`；`ImageIo.wang` 是 core 里唯一 `import fs` 的模块。wasm/web 目标只要不装载 `ImageIo.wang`，core 就没有 fs 依赖。
- 调用方（`main.wang`、`DemoCube.wang`、`DemoPlatform.wang`、`DemoUi.wang`、`editor/RunEditor.wang`、`game/RunMario.wang`）的落盘调用改为 `image_io.save_png(...)`。

**Wang 侧（上游）：**
- wasm bundle 模块键归一化为项目根相对路径，剥离 Windows `\\?\` 设备前缀与盘符；未链接包在 loader/checker 阶段立即干净报错（退出 65），不再 CPU 挂起。
- 修复原生 `fs_call` 漏配 `#[cfg(not(target_arch = "wasm32"))]` 导致 wasm32 目标重复定义（E0428）的编译阻塞。

## 2. 怎么构建 / 怎么跑

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
# 构建 web bundle（产物：bundle.json + wang_wasm.wasm + index.html + wang.pack.json）
& $w build src\web\DemoWeb.wang --target wasm -o build\wasm
# Node 无浏览器冒烟（复用 wang 仓 tests/wasm_smoke.mjs 协议；本仓脚本在 src\web\web_smoke.mjs）
node src\web\web_smoke.mjs build\wasm
```

产物目录 `build\wasm\`：bundle 含 18 个模块（fs 已不在图内）。

## 3. 构建命令输出（原文）

```
wang wasm: wrote build\wasm (bundle: 18 module(s), runtime: 1269 KB)
wang wasm: serve it with `python -m http.server -d build\wasm` and open http://localhost:8000
```

## 4. Node 运行输出（原文，320×180）

端到端 node 进程 **17.42 s**（含 wasm 实例化、bundle 装载、check、渲染），退出 0：

```
web probe: resolution=320x180
render: triangles=62 drawn=46 culled=16 pixels=35134 ms_setup=1849 ms_raster=3287
frame_hash=-498019504515259
webgpu status='partial: wasm software path only; WebGPU bridge absent'
webgpu open: ok=false code=partial error='platform: backend "webgpu" GPU path blocked: wasm host GPU bridge absent; only the wasm software framebuffer path can run'
webgpu caps: present_mode=wasm-software software=true has_gpu=false has_window=false has_input=false
wang wasm ok (abi 1)
```

引擎内部统计（wasm 解释器）：setup 1849 ms、raster 3287 ms；端到端 17.42 s。

## 5. 与 native 的 hash 比对（同场景、同分辨率）

native AOT（`build\verify\blackengine.exe --mode bench`，改动后源码重建）原文：

```
frame320: 320x180 tris=62 drawn=46 pixels=35134 setup=7ms raster=13ms hash=-498019504515259
frame640: 640x360 tris=62 drawn=46 pixels=140452 setup=5ms raster=39ms hash=-7268564506994976
```

| 分辨率 | native hash | wasm hash | pixels（native / wasm） | 结论 |
|---|---|---|---|---|
| 320×180 | `-498019504515259` | `-498019504515259` | 35134 / 35134 | **逐位一致** |
| 640×360 | `-7268564506994976` | 未跑（wasm 性能预算不足，见 §6） | 140452 / — | — |

320×180 三角形数（62）、绘制数（46）、剔除（16）、像素数（35134）两边一致，帧哈希一致：wasm 软件光栅路径与 native 产出同一帧像素。

## 6. 性能预算（本机实测）

| 路径 | 320×180 setup | 320×180 raster | 端到端 |
|---|---|---|---|
| native AOT | 7 ms | 13 ms | 秒级 |
| wasm 解释器 | 1849 ms | 3287 ms | **17.42 s** |

- wasm 同帧比 native 慢约两个数量级（raster 约 250 倍）；320×180 在 30 s 观察窗内**能跑完一帧**，640×360 未在 wasm 上尝试（按比例已超出浏览器可接受预算）。
- 结论：当前 wasm 后端**只能跑玩具/单帧校验，不能跑实时引擎**。动画帧需要要么把热点光栅下沉到 wasm 内原生代码，要么另立低分辨率/低像素预算。

## 7. 已测边界（隔离探针矩阵，本机 Node；历史证据保留）

| 探针 | 内容 | 结果 | 耗时 |
|---|---|---|---|
| hello / tour（wang 仓示例） | 纯 Wang，print / 算术 / json | 退出 0 | 0.23 s |
| C `CLoop.wang` | 10 万次 while 累加 | 退出 0，`acc=4999950000` | 0.35 s |
| D `DList.wang` | 1000 次 List push/get 求和 | 退出 0，`sum=999000` | 0.31 s |
| G1 `GStopwatch.wang` | `import stopwatch;` 计时 | 退出 0 | 0.33 s |
| H `HMain.wang` + `HLib.wang` | sibling 两本地文件 | 退出 0，`hello from lib` | 0.23 s |
| F `FFs.wang` | `import fs;` 未调用 fs 函数 | 退出 0（builtin 已注册，未触达桩） | 0.22 s |
| K `KMain.wang` → `KLib.wang` | 本地包装模块 `import fs`，未调用 | 退出 0，`lib` | 0.20 s |
| G `GCallFs.wang` | `import fs` 并调用 `fs.write_text` | 退出 1，`Sys.FsWriteText is not available in the WebAssembly runtime`（运行期桩诊断，不挂起） | 0.22 s |
| N `NMain.wang` | 导入未注册包 `nope` | build/checker 期退出 1，`package \`nope\` is not declared in wang.toml [dependencies]` | 0.10 s |
| G3 `GOs.wang` | `import os;` 未调用 os 函数 | 退出 0（builtin 已注册，未触达桩） | 0.21 s |

探针源码在 `scratch/web-probe/`（中间证据，非交付物）。口径：builtin 包（`fs`/`os`）在 bundle 里已注册，仅 `import` 不报错；**实际调用**其受保护原语时 wasm 桩返回显式 `[Unsupported]` 诊断并退出，不进入宿主原语、不 CPU 挂起；从未注册的第三方包在 checker 阶段即快速失败。

## 8. 缺什么 / 下一步要动的模块

**引擎侧（BlackEngine）**：
1. wasm 宿主桥：通过 `call_extern` 把帧缓冲 RGB 字节交给 JS（canvas `putImageData` 或回传 base64），替代文件落盘；当前无 canvas present 通道、无输入事件绑定。
2. WebGPU 桥：adapter/device/swapchain 绑定、着色器提交、渲染目标直连，属后续阶段；`BackendWeb.wang` 当前 `open()` 显式返回 `partial` + 错误文本，不冒充 GPU 可用。
3. wasm 性能：热点光栅/阴影需下沉或降分辨率，才能从"单帧校验"走到实时。

**Wang 侧（上游）**：
1. wasm bundle 模块名相对化、`\\?\` 前缀剥离：本轮已修。
2. 未链接包深导入图干净报错：实测未注册包在 checker 阶段即快速失败退出、builtin fs/os 实际调用走 wasm 桩返回显式 `[Unsupported]` 诊断退出，均不 CPU 挂起；此前观察到的满载挂起发生在执行期（fs 不可用 host 原语），core 解耦 fs 后该路径不再进入引擎图。
3. 解释器在 wasm32 的性能预算需另立基线。

## 9. 状态标签口径

- wasm 软件帧缓冲闭环（单帧渲染 + 帧哈希对齐 native）：**`[working]`**。
- 实时动画 / 640×360：**`[blocked]`**（wasm 解释器性能预算不足）。
- WebGPU / canvas present / 输入：**`[blocked]`**（宿主桥缺失）。
- `BackendWeb.wang` 能力表：`partial: wasm software path only; WebGPU bridge absent`。
