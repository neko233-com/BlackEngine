# Mobile / shader target 能力面（诚实边界）

本文件只记录**本车道真实跑过的命令与结果** + 只读调查结论。没有在本机产出 APK / IPA，
没有做真机 shader 验证；不把「源生成」写成「validator 验证」。

## 1. 交付文件

| 文件 | 作用 |
|---|---|
| `src/tools/platform_targets.wang` | 平台目标矩阵（5 目标）+ 解析/序列化/校验 + 报告 + shader 后端面（6 项） |
| `tests/platform_targets.test.wang` | 解释器 + native 双套件契约测试（11 项） |
| `docs/mobile-shader-targets.md` | 本文件 |

未改动其它文件（含 `docs/interface-lock.md`）；未做 git 写操作。

## 2. 本机能力面（命令 + 输出摘要，2026-12-11）

只读探测命令（PowerShell）：

```powershell
foreach ($n in @('java','javac','gradle','keytool','apksigner','xcodebuild','swiftc','ipa','glslangValidator','spirv-val','naga','dxc','glslc','wix','dotnet','node')) {
  $p = Get-Command $n -ErrorAction SilentlyContinue
  if ($p) { Write-Output ($n + ' => ' + $p.Source) } else { Write-Output ($n + ' => MISSING') }
}
foreach ($v in @('JAVA_HOME','ANDROID_HOME','ANDROID_SDK_ROOT')) {
  $val = [Environment]::GetEnvironmentVariable($v)
  if ([string]::IsNullOrEmpty($val)) { Write-Output ($v + ' = <empty>') }
}
```

输出摘要：

```text
java => MISSING / javac => MISSING / gradle => MISSING / keytool => MISSING / apksigner => MISSING
xcodebuild => MISSING / swiftc => MISSING / ipa => MISSING
glslangValidator => MISSING / spirv-val => MISSING / naga => MISSING / dxc => MISSING / glslc => MISSING
wix => MISSING / dotnet => MISSING / node => C:\Languages\nodejs\node.exe
JAVA_HOME = <empty> / ANDROID_HOME = <empty> / ANDROID_SDK_ROOT = <empty>
```

补充：`Test-Path 'C:\Program Files\WiX Toolset v7.0\bin\wix.exe'` → `True`（存在但不在 PATH）。
Wang 编译器：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`。

## 3. 平台目标矩阵（模块事实）

状态取值只有 `verified` / `planned` / `blocked`；`blocked` 必有原因；目标名唯一，列表稳定顺序。
报告命令 `& $w run src\tools\platform_targets.wang -- report` 的真实摘要：

```text
summary: targets=5 verified=1 planned=2 blocked=2 shaders=6 shader_verified=2 shader_blocked=4
```

| 目标 | build 命令（只读引用） | 状态 | 前置 | 阻塞原因 |
|---|---|---|---|---|
| windows-x64 | `& .\tools\be.ps1 build`；校验 `& .\tools\be.ps1 test` | verified | wang-cli, native-aot | — |
| linux-x64 | `wang build-bin src\main.wang --backend native --no-plugins -o build\be-linux` | planned | wang-cli, linux-cross-c-compiler | 未验证；本机仅 windows ready，无构建机/交叉编译器 |
| android-arm64 | `powershell -File ..\wang\scripts\build-apk.ps1 -Jdk <JDK17> -AndroidSdk <SDK35>`；校验 `apksigner verify --verbose dist\wang-playground.apk` | blocked | JDK17, SDK platform 35, build-tools 35.0.0, NDK | 三个 ANDROID/JAVA 环境变量空；java/javac/keytool/apksigner MISSING；SDK 35 缺失 |
| ios-arm64 | `macOS Xcode: xcodebuild (命令未验证)` | blocked | macOS, Xcode+xcodebuild, 设备/模拟器 | xcodebuild/swiftc/ipa MISSING；Windows x64 无 Apple SDK |
| web-wasm | `wang build src\web\demo_web.wang --target wasm -o build\wasm`；校验 `node web\validate.mjs build\wasm` | planned | wang wasm target, node | 未验证 BlackEngine web 路径；GPU 路径 blocked |

口径说明：
- windows 的 verified 指本机已跑过 `be.ps1 build/test`（见根 AGENTS.md 命令面），本车道未重跑构建。
- web-wasm 的 planned 依据：`docs/webgpu-web-validation.md` 只在 wang 的 `hello.wang` 示例上验证过
  wasm bundle + 离线清单；BlackEngine 的 `demo_web.wang` 构建与浏览器运行本车道未跑。
- 上游脚本 `wang\scripts\build-apk.ps1` 产出的是 **wang playground APK**，不是 BlackEngine 产物；
  即使 JDK/SDK 补齐，BlackEngine Android 原生后端仍 `[blocked]`（见 `src/platform/backend_android.wang`：
  缺 NDK 交叉编译器 + 无 FFI）。

## 4. GPU / shader 能力面

模块内 `shader-backends` 六项（`wang run ... -- report` 原文）：

| id | status | 关键事实 |
|---|---|---|
| vulkan | verified | loader + 离屏三角形/UBO/纹理回读已实测；SPIR-V 内联进 GPU pass；离线 validator 缺失 |
| webgpu | blocked | wasm 宿主 `has_gpu=false`，无 GPU 桥；只有 WGSL 源生成 |
| metal | blocked | 无 macOS/Xcode 设备；只有 MSL 源生成 + 语法自检 |
| dxr | verified | 只读扩展探测：`VK_KHR_ray_tracing_pipeline` / `VK_KHR_acceleration_structure` / `VK_KHR_ray_query` 在 RTX 2080 SUPER 上暴露；无 BLAS/TLAS/raygen 管线；**不是** D3D12 DXR 实现 |
| dlss | blocked | 专有 SDK 未安装/未授权；无 FFI 绑定；图灵卡不满足 DLSS 5 特性 |
| spirv-validator | blocked | glslangValidator/spirv-val/naga/dxc/glslc 全 MISSING；魔数+长度+sha256 指纹比对不等于离线验证 |

**必须明确的区分**：

> `shader source generation is NOT validator verification; wsc emits WGSL/MSL/SPIR-V bytes;
> only an offline validator or a real GPU device verifies semantics`

- wsc（`C:\Users\14170\Desktop\Code\neko233-Projects\wang-shader-compiler`）是独立纯 Wang 仓库，
  CLI 子命令：`parse` / `ast` / `check` / `format` / `ir` / `reflect` / `spirv` / `spirv --list` /
  `wgsl` / `msl`。README 明确写 WGSL 与 MSL **本机无 validator**，门限只有结构 + 确定性。
- 同一 README 对 W3 SPIR-V 的自述是「未过官方 spirv-val、未真 Vulkan 加载」；而
  BlackEngine `docs/graphics-backends.md` 记录若干 wsc 生成的 SPIR-V 曾过官方 `spirv-val`
  （220 words/880 B、292 words/1168 B 等）。两处口径不一致，本车道**未复跑**离线 validator，
  故只写「已登记指纹 / 曾记录通过」，不写「本机验证通过」。
- Vulkan GPU pass 里内联的 SPIR-V 是手写/已登记字节序列，`vkCreateShaderModule` 不校验内容；
  真出画证据见 `docs/graphics-backends.md`，不是本车道产出。

## 5. 补工具后如何验证（未在本机执行）

### Android APK

1. 安装 JDK 17+ 与 Android SDK `platforms;android-35`、`build-tools;35.0.0`。
2. 运行（把路径换成实际安装位置）：

```powershell
powershell -File C:\Users\14170\Desktop\Code\neko233-Projects\wang\scripts\build-apk.ps1 `
  -Jdk C:\path\to\jdk-17 -AndroidSdk C:\path\to\Android\Sdk
```

3. 脚本内部依次跑 `aapt2 compile/link`、`javac`、`d8`、`zipalign`、`keytool`、`apksigner sign`、
   `apksigner verify --verbose`，成功时输出 `dist\wang-playground.apk`。
4. 这只验证 wang playground 打包链路；BlackEngine APK 仍需 NDK 交叉编译器 + FFI/宿主桥，
   目前 `[blocked]`。

### iOS IPA

只能在 macOS + Xcode 上做：安装 Xcode/命令行工具（提供 `xcodebuild`、`swiftc`），
用 Apple 签名与设备/模拟器构建；`ipa` 产物与 Metal 真机 shader 均**本机无法验证**。
MSL → `metallib` 有两条路线：运行时 `newLibraryWithSource`（默认，首次启动编译开销需实测）
或构建期 Xcode `metal` 预编译（可选）。见 `docs/shader.md` §5、`src/graphics/metal.wang`。

### GPU / shader validator

在有 `spirv-val` / `glslangValidator` / `naga` / `dxc` 的机器上，对 wsc 产物逐个离线校验；
WGSL 走浏览器 WebGPU `createShaderModule` 的编译诊断，MSL 走 Apple `metal` 或真机
`newLibraryWithSource`。没有这些步骤，只能说「源可生成」，不能说「已验证」。

## 6. 本车道命令与结果（全部本机实跑）

```text
& $w check src\tools\platform_targets.wang
exit=0 | ok: 2 module(s), 34 function(s), 5 struct(s)

& $w test tests\platform_targets.test.wang -j 1
exit=0 | running 11 test(s) with 1 thread(s)
       | result: 11 passed, 0 skipped, 0 failed, 11 total

& $w test tests\platform_targets.test.wang --native -j 1
exit=0 | native: 11 passed, 0 failed, 0 unsupported, 1 file(s)

& $w run src\tools\platform_targets.wang -- report
exit=0 | summary: targets=5 verified=1 planned=2 blocked=2 shaders=6 shader_verified=2 shader_blocked=4
       | 逐目标 build/verify/status/prereq/block + 6 条 shader 后端 + gate 声明
```

覆盖点：稳定顺序、默认矩阵校验、serialize/parse 往返同字节、report 二次生成同字节、
summary 计数、query 命中与空哨兵、重复名/非法状态/blocked 无原因拒绝、注释与未知键解析、
矩阵间无共享可变状态。

## 7. 未验证 / 阻塞

- **APK / IPA：未验证（本机未产出）**。缺 JDK17、Android SDK 35、Xcode；见 §5。
- **BlackEngine Android 原生后端：[blocked]** 缺 NDK 交叉编译器 + 无 FFI（`backend_android.wang`）。
- **iOS Metal 真机 shader：[blocked]** 缺 macOS/Xcode 设备；MSL 仅源生成（`metal.wang`）。
- **WebGPU 真机 GPU：[blocked]** 宿主 `has_gpu=false`；WGSL 仅源生成。
- **WGSL / MSL validator：[blocked]** 两类 validator 本机均缺失；wsc 只有结构 + 确定性门限。
- **spirv-val 复验：未验证** 本机二进制缺失；报告的 SPIR-V 指纹来自既有文档记录，本车道未复跑。
- **全量测试：未跑**（按任务要求「不要跑全量」），状态未验证。