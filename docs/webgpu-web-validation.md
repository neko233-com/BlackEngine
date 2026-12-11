# WebGPU wasm 打包后的 Web 验证

本文件只记录**已跑过的命令与结果**。真 WebGPU 后端、浏览器真机 GPU 路径均未实现/未跑，见 §5。

## 1. 交付文件

| 文件 | 作用 |
|---|---|
| `src/webgpu/webgpu_probe.wang` | 纯 Wang，产出确定性 web 验证清单文本；零全局可变状态 |
| `tests/webgpu_probe.test.wang` | 解释器 + native 双套件契约测试 |
| `web/validate.mjs` | Node 脚本：离线查三件套 + bundle 结构 + wasm 魔数；浏览器可用时查 WebGPU，不可用 SKIP |
| `docs/webgpu-web-validation.md` | 本文件 |

未改动任何既有文件（含 `docs/interface-lock.md`）；未做 git 写操作。

## 2. 只读调查结论（先于实现）

### 2.1 `wang build --target wasm` 与产物

`wang build --help` 原文关键行：

```
      --target <TARGET>              `native` (wang2cpp + C++ compiler) or `wasm` [default: native]
  -o, --out <OUT>                    Output directory
```

实现位于上游 `crates/wang-core/src/wasm_bundle.rs`：写 `bundle.json`、`wang_wasm.wasm`、`index.html`。实测 `wang build examples/hello.wang --target wasm` 还多写一个 `wang.pack.json`（`format: wang-pack/1`, `target: wasm`），属附加打包元数据；验证器只强制检查前三件套。

`bundle.json` 实测结构：顶层 `format: "wang-bundle/1"`、`entry: string`、`files: [{name, source}]`。`index.html` 内联 `const bundle = {...};`，再 `fetch('wang_wasm.wasm')` 取运行时。运行时宿主导入只有 `wang_host_print` / `wang_host_now_ms`（`crates/wang-wasm/src/lib.rs`）。

### 2.2 WebGPU 绑定缺口（确认存在，不是猜测）

- 上游 `crates/wang-wasm/src/lib.rs` 只声明 `wang_host_print(ptr, len, is_err)` 与 `wang_host_now_ms()` 两个 import。**没有** `navigator.gpu` / `requestAdapter` / `requestDevice` / `GPUDevice` / `GPUCanvasContext` 任何绑定。
- 上游 README：`wangui` 是独立 Rust crate；Wang 的 wgpu/WebGPU 层标 `[planned]`。
- BlackEngine 侧 `src/graphics/webgpu.wang`：`linked() == false`，`open_error() == graphics: backend "webgpu" not available in this build`，`host_gpu_bridge_missing()` 写明 `wasm host has no GPU bridge (has_gpu=false)`。
- `src/platform/backend_web.wang` 标 `[partial]`；`docs/web.md`、`docs/platforms.md` 同为 `[blocked]`。
- 全仓 `Select-String` 搜 `WebGPU|webgpu|navigator.gpu|requestAdapter|GPUDevice|GPUCanvasContext`：命中均为文档/后端状态文本，无任何宿主 GPU 桥实现。

结论：浏览器侧 WebGPU 能力只能由 `web/validate.mjs` 在 JS 里探测；Wang 程序本身不能申请 adapter/device。清单里的 `gpu=` 行是**待检查项**，不是"GPU 可用"声明。

### 2.3 仓库现状

BlackEngine 原先无 `web/` 目录、无 JS 文件（新增 `web/validate.mjs` 后才有）。已有 `src/web/web_smoke.mjs`（Node 无浏览器冒烟）和 `src/web/demo_web.wang`（软件单帧 wasm 入口），本次未改动。

## 3. 清单格式与契约

`wang run src/webgpu/webgpu_probe.wang` 输出（LF，末行一个换行，共 410 字节）：

```
BE-WEBGPU-CHECKLIST=1
bundle_path=build/wasm
canvas=320x180
file=index.html:min=1:contains=wang_wasm.wasm,const bundle
file=wang_wasm.wasm:min=8:magic=0061736d
file=bundle.json:min=2
bundle_format=wang-bundle/1
bundle_entry=nonempty
bundle_files=nonempty
gpu=navigator.gpu
gpu=requestAdapter
gpu=requestDevice
gpu=canvasContext
feature=depth-clip-control
feature=texture-compression-bc
feature=timestamp-query
```

- 字段无双引号（Wang 字符串字面量不能转义引号），`key=value` 逐行解析。
- `file=` 行以 `:` 分字段：`name`、`min=` 最小字节数、`magic=` 首 4 字节十六进制、`contains=` 逗号分隔子串。
- `gpu=` / `feature=` 仅在浏览器环境检查；无浏览器一律 SKIP。
- 二次生成同字节：`run1 bytes=410 run2 bytes=410 identical=true`（Node `execFileSync` 两次取原始 Buffer 比较）。
- 零全局可变状态：文件没有顶层 `var`/全局可变对象；`default_config()` 每次返回新 `WebGpuProbeConfig`，新 `List<string>`。测试 `no_global_mutable_state` 对返回列表 push 后确认新配置不受影响。

## 4. 已验证（全部本机实跑）

Wang 编译器：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`

### 4.1 静态检查 / 双测试

```
& $w check src\webgpu\webgpu_probe.wang
exit=0
ok: 1 module(s), 5 function(s), 1 struct(s)

& $w test tests\webgpu_probe.test.wang -j 1
exit=0
running 6 test(s) with 1 thread(s)
test checklist_file_contract ... ok (0 ms)
test checklist_gpu_contract ... ok (0 ms)
test custom_config_checklist ... ok (0 ms)
test default_config_fields ... ok (0 ms)
test deterministic_checklist ... ok (0 ms)
test no_global_mutable_state ... ok (0 ms)

result: 6 passed, 0 skipped, 0 failed, 6 total

& $w test tests\webgpu_probe.test.wang --native -j 1
exit=0
native: 6 passed, 0 failed, 0 unsupported, 1 file(s)

node --check web\validate.mjs
exit=0
```

### 4.2 真 wasm 构建 + 验证器

```
& $w build "C:\Users\14170\Desktop\Code\neko233-Projects\wang\examples\hello.wang" --target wasm -o $env:TEMP\be-webgpu-validate
exit=0
wang wasm: wrote C:\Users\14170\AppData\Local\Temp\opencode\be-webgpu-validate (bundle: 1 module(s), runtime: 1269 KB)
wang wasm: serve it with `python -m http.server -d ...` and open http://localhost:8000

产物：bundle.json 301 B / index.html 10595 B / wang_wasm.wasm 1299515 B / wang.pack.json 133 B
```

`node web\validate.mjs <目录> <目录>\web-checklist.txt` 与省略清单走内置默认值，两次均 `exit=0`：

```
PASS | file index.html | 10595 bytes
PASS | file wang_wasm.wasm | 1299515 bytes
PASS | file bundle.json | 301 bytes
PASS | bundle.json format | wang-bundle/1
PASS | bundle.json entry | hello.wang
PASS | bundle.json files | 1 module(s)
PASS | bundle.json entry resolves | hello.wang
PASS | index.html inline bundle | 1 module(s), format=wang-bundle/1
PASS | index.html wasm fetch | wang_wasm.wasm referenced
SKIP | browser WebGPU | no Playwright installed — browser checks skipped
...（gpu navigator.gpu / requestAdapter / requestDevice / canvasContext、3 个 feature 全 SKIP）
SUMMARY: 9 PASS, 0 FAIL, 8 SKIP
validate: OK
```

反向验证（证明检查不是写死的）：复制产物到 `%TEMP%\be-webgpu-validate-bad`，把 `wang_wasm.wasm` 第 2 字节改成 `ff`，魔数变 `00ff736d`：

```
FAIL | file wang_wasm.wasm magic | expected 0061736d, got 00ff736d
SUMMARY: 8 PASS, 1 FAIL, 8 SKIP
exit=1
```

魔数 `0061736d` 另由上游资产文件 `crates/wang-core/assets/wang_wasm.wasm` 前 8 字节 `0061736d01000000` 复核。

## 5. 未验证 / 阻塞 / 计划

- **浏览器真机 WebGPU：未验证。** 本机 `node` v24.19.0；`playwright` / `playwright-core` / `puppeteer` 动态 import 全部 `ERR_MODULE_NOT_FOUND`。`validate.mjs` 走 SKIP 路径，不伪造 PASS/FAIL。OpenCode 内置 browser 工具可用，但本次未启动本地 HTTP 服务并用真浏览器跑 wasm 页面，故不宣称已验证。
- **真 WebGPU 后端（adapter/device/swapchain/WGSL 提交）：[blocked]** 缺 Wang 运行时 GPU 桥；`backend_web.wang` 为 `[partial]`，`graphics/webgpu.wang` 显式 `linked() == false`。属上游 + 引擎侧后续工作，不在本文件范围。
- **canvas present / 输入事件：[blocked]** 同因宿主桥缺失（见 `docs/web.md` §8）。
- **wasm 实时动画 / 640×360：[blocked]** 解释器性能预算不足（历史实测 320×180 端到端 17.42 s，见 `docs/web.md` §6）；本任务只做离线清单校验，未跑渲染帧。
- **`feature=` 项语义：** 报告 adapter 是否暴露该可选 feature；缺失记 SKIP 而非 FAIL，避免把可选能力误判为错误。

## 6. 复现步骤

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
$out = "$env:TEMP\opencode\be-webgpu-validate"

& $w run src\webgpu\webgpu_probe.wang                       # 看清单
& $w check src\webgpu\webgpu_probe.wang
& $w test tests\webgpu_probe.test.wang -j 1
& $w test tests\webgpu_probe.test.wang --native -j 1
node --check web\validate.mjs

& $w build "C:\Users\14170\Desktop\Code\neko233-Projects\wang\examples\hello.wang" --target wasm -o $out
# 把 wang run 的 stdout 落为 $out\web-checklist.txt（须原始字节，避免 PowerShell UTF-16 重定向）
& $w build "C:\Users\14170\Desktop\Code\neko233-Projects\wang\examples\hello.wang" --target wasm -o $out
node -e "const {execFileSync}=require('node:child_process');const fs=require('node:fs');fs.writeFileSync(process.argv[1],execFileSync(process.argv[2],['run','src/webgpu/webgpu_probe.wang']))" "$out\web-checklist.txt" "$w"
node web\validate.mjs $out "$out\web-checklist.txt"
node web\validate.mjs $out "$out\missing.txt"              # 内置默认值路径
```