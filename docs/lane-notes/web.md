# Web（wasm）车道笔记 — 边界实测

日期：2026-12-10，Windows x64，wang 1.0.0 debug（`wang\target\debug\wang.exe`）。
目标：验证 BlackEngine 在 Web（wasm）目标上能跑多远，给出可复现证据；不把"能编译"写成"能跑"。

## 交付文件

- `src/web/demo_web.wang` — wasm 友好入口：与 `src/main.wang` 同场景（地面 + 红方块 + 蓝方块 + 黄棱锥 + 方向光阴影），不 `import fs` / `os`；`render_scene` 渲到内存 `image.Image`，`io.println` 打分辨率、三角数、绘制像素、raster 毫秒、`frame_hash`，并问 `platform.platform_status("webgpu")` 与 `platform_open("webgpu", …)`，证明 GPU 路径显式拒绝而非静默成功。
- `src/web/web_smoke.mjs` — Node 冒烟，复用 wang 仓 `tests/wasm_harness.mjs` 协议：实例化内嵌 wasm 运行时、喂 bundle、转发 stdout/stderr、按退出码表达成败；附带 Windows 打包绝对路径名的归一化补丁（见下）。
- `docs/web.md` — Web 目标状态、构建/跑法、真实输出、缺口与下一步。

## 命令与原文

### 1. check（编译期）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\web\demo_web.wang
```

原文：

```
ok: 19 module(s), 218 function(s), 24 struct(s)
```

### 2. wasm 构建

```powershell
& $w build src\web\demo_web.wang --target wasm -o build\wasm
```

原文：

```
wang wasm: wrote build\wasm (bundle: 19 module(s), runtime: 1180 KB)
wang wasm: serve it with `python -m http.server -d build\wasm` and open http://localhost:8000
```

产物：`bundle.json` 0.10 MB、`index.html` 0.11 MB、`wang_wasm.wasm` 1.15 MB、`wang.pack.json` 0.00 MB；bundle 19 模块。

### 3a. wang 仓原始冒烟（未打补丁）

```powershell
node C:\Users\14170\Desktop\Code\neko233-Projects\wang\tests\wasm_smoke.mjs build\wasm
```

原文（0.25 s，退出 65）：

```
error: cannot load `?/C:/Users/14170/Desktop/Code/neko233-Projects/BlackEngine/src/core/bmath.wang`: not present in the bundle
error: cannot load `?/C:/Users/14170/Desktop/Code/neko233-Projects/BlackEngine/src/core/image.wang`: not present in the bundle
error: cannot load `?/C:/Users/14170/Desktop/Code/neko233-Projects/BlackEngine/src/core/scene.wang`: not present in the bundle
error: cannot load `?/C:/Users/14170/Desktop/Code/neko233-Projects/BlackEngine/src/render/pipeline.wang`: not present in the bundle
error: cannot load `?/C:/Users/14170/Desktop/Code/neko233-Projects/BlackEngine/src/platform/platform.wang`: not present in the bundle
wang wasm exited with 65
```

### 3b. 本仓补丁冒烟

```powershell
node src\web\web_smoke.mjs build\wasm
```

结果：30 s 观察窗内无 stdout/stderr；node CPU 29.77 s 满载、驻留 41 MB；未到 `main`，人工终止。无退出码可贴。

### 4. native 基线复核（同场景 640×360）

```powershell
.\build\be\blackengine.exe --mode demo
```

原文：

```
platform matrix:
  soft: implemented
  d3d12: blocked: needs Wang native FFI (AOT rejects extern fn)
  vulkan: blocked: no NDK cross toolchain and no native FFI
  metal: blocked: no Xcode cross toolchain and no native FFI
  webgpu: partial: wasm software path only; WebGPU bridge absent
  wechat: planned: wasm build + mini-game adapter
  switch: blocked: Nintendo NDA SDK required; skeleton only
frame: 640x360 tris=62 drawn=46 pixels=140452 setup=1ms raster=29ms hash=6068879077612132
modes: demo | bench | shots | version; editor and game ship as build\editor, build\mario
```

native 基线 hash `6068879077612132` 与既有记录一致。wasm 未产出 hash，本轮不做比对。

## 隔离探针（定位失败层）

探针目录 `scratch/web-probe/`；bundle 输出 `scratch/web-probe/dist-*`。

| 探针 | 断言 | 结果 | 耗时 |
|---|---|---|---|
| wang `examples/tour.wang` | 纯 Wang 运行时可用 | 退出 0，7 行输出齐全 | 0.23 s |
| `c_loop.wang` 10 万次累加 | 算术解释器速度 | 退出 0，`acc=4999950000` | 0.35 s |
| `d_list.wang` 1000 push/get | List 可用 | 退出 0，`sum=999000` | 0.31 s |
| `g_stopwatch.wang` | stopwatch 内置包可用 | 退出 0 | 0.33 s |
| `h_main.wang` + `h_lib.wang` | sibling 本地多文件（补丁后） | 退出 0，`hello from lib` | 0.23 s |
| `f_fs.wang` 直接 `import fs;` | fs 在 wasm bundle 是否链接 | 退出 65 | 0.2 s |
| `k_main.wang` → `k_lib.wang` 引 fs | 本地包装模块引 fs | 退出 65 | 0.2 s |
| `g_os.wang` `import os;` | os 在 wasm bundle 是否链接 | 退出 65 | 0.14 s |
| `e_stage.wang` → image → png → fs | 引擎帧缓冲链 | CPU 挂起，无输出 | >30 s 终止 |

未链接包报错原文（fs / os 同型）：

```
error: package import `fs` is not linked in this bundle; rebuild the library with `wang build-lib`
  --> f_fs.wang:2:1
  |
2 | import fs;
  | ^^^^^^^^^^
```

## 结论

1. **Web 目标：`[blocked]`，未验证通过。** 引擎全图在 wasm 上到不了 `main`，无帧、无 `frame_hash`。
2. 卡住的层：
   - **运行时缺 API（主因）**：wasm bundle 运行时不链接 `fs` / `os`（`net` / `ws` 同理）；`image.wang` / `png.wang` 顶层 `import fs;`，core 帧缓冲模块无法装载，渲染管线无从启动。
   - **打包层缺陷**：Windows 下 wasm bundle 保留 `\\?\` 绝对路径模块名，运行时相对解析匹配不上，退出 65 `not present in the bundle`。`web_smoke.mjs` 内的归一化补丁只用于本机取证，不是上游修复。
   - **次级未定位项**：三跳的 image/png/fs 图在补丁后 CPU 挂起且不报 fs 链接错误；两跳本地包装模块能干净报错。疑似 wasm loader/checker 对深导入图的缺陷，需上游 wang 侧复核。
3. **WebGPU**：wasm 侧无宿主 GPU 桥、无 canvas present、无输入绑定；`backend_web.wang` open 显式 `partial` + 错误文本，不存在静默软件回退。
4. wasm 当前最小闭环：单文件纯 Wang（print / 算术 / List / stopwatch），退出 0。引擎场景、光栅、阴影、帧缓冲哈希均未在 wasm 跑到。

## 下一步（动哪些模块）

- 引擎 core：把 `save_png` / `save_ppm` / `write_png` 落盘路径从 `image.wang` / `png.wang` 拆到 host-only 模块，纯内存帧缓冲与 `frame_hash` 去 fs 化（core 车道）。
- 平台层：经 `call_extern` 把帧缓冲 RGB 字节交 JS 做 canvas present；再评估 WebGPU adapter/device/swapchain 桥。
- 上游 wang：修 wasm bundle 模块名相对化；修深导入图未链接包挂起；复测 wasm32 解释器性能预算。

## 边界声明

- 本轮未改 `src/core/*`、`src/render/*`、`src/ui/*`、`src/platform/*`、`src/game/*`、`src/editor/*`、`src/main.wang`、`docs/interface-lock.md`，也未改 wang 仓任何文件。
- `scratch/web-probe/` 为中间探针，不属于交付物；结论以 `docs/web.md` 为准。
