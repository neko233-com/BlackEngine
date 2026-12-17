# BlackEngine-Demo3D

独立 git demo 仓库。**不是** BlackEngine 主仓模块，不修改主仓 / wang 仓库任何文件。
纯 Wang 实现的小型 3D 玩法 demo：**二次元（cel / anime）渲染** + 确定性玩法，
软件光栅，无 GPU / FFI 依赖，可在 APK / 无 GPU 环境运行。

## 玩法

旋转的玩家立方体在地面网格上移动；三座浮动金字塔是目标。用显式输入驱动，
靠近目标（XZ 距离 < 0.95）时按 action 拾取，得分 +1。

输入映射（demo 不读真实键盘，键盘只由宿主映射到 `Input` 传入 `step`）：

| 键（约定） | Input 字段 |
|---|---|
| W / S | `dz = +1 / -1` |
| A / D | `dx = -1 / +1` |
| Q / E | `orbit = -1 / +1`（相机环绕） |
| Space | `action = true`（拾取） |

`step(state, input, dt)` 是纯函数：无墙钟、无随机源、无可变模块全局。同一输入流双跑逐字段一致。

## 二次元表现

在原有玩法之上加纯软件 cel 渲染（`src/anime3d.wang`）：

- **Toon ramp**：漫反射量化为 4 级（赛博都市）或 3 级（幻想森林）平涂色阶
- **描边**：屏幕空间边缘检测（RGB 曼哈顿距离阈值 48），基于快照，顺序无关
- **Rim light**：`1-dot(n,V)>0.55` 时向 rim 色插值；**卡通高光**：`dot(n,half)>0.82` 时向 highlight 插值
- **天穹渐变 + 远景**：逐行渐变天空、确定性太阳/星点、6x6 地面网格、8 座雾色尖塔
- **命中特效**：12 个确定性火花方块 + HUD 上下闪条
- **像素风 HUD**：带边框得分面板、角标
- **双调色板**：`Anime3DPalette(0)` 赛博都市 / `Anime3DPalette(1)` 幻想森林

公开 PascalCase API：`Anime3DPalette`、`Anime3DOutline`、`Anime3DToonLevel`、`Anime3DShade`、`Anime3DRender`。
渲染核心纯计算，不读 fs / 不用墙钟 / 不用随机源；时间种子由 `AnimeScene.t` 传入。
`AnimeScene` 是 `demo.State` 的纯数据快照，渲染模块不反向 import，避免循环依赖。

## 依赖边界

**自带最小实现**，`wang.toml` 无 git+tag 依赖：

| 本地模块 | 作用 | 与 BlackEngine 的关系 |
|---|---|---|
| `src/wmath.wang` | Vec3 / Mat4 / 透视 / look_at | 只读参考 `src/core/bmath.wang`，重写子集 |
| `src/bits.wang` | 算术 XOR（Wang 无位运算） | 参考 `src/core/png.wang`，本地构建查找表，无全局可变状态 |
| `src/frame.wang` | RGB8 帧缓冲 + 深度三角形填充 + 色彩工具 | 参考 `src/core/image.wang`，自写最小光栅 |
| `src/anime3d.wang` | cel 渲染：toon / 描边 / rim / 高光 / 天穹 / 火花 | 新代码，纯计算 |
| `src/png.wang` | 纯 Wang PNG 编码（stored DEFLATE） | 参考 `src/core/png.wang` |
| `src/image_io.wang` | `fs.write_bytes` 落盘 | 参考 `src/core/image_io.wang` |
| `src/shot_check.wang` | PNG 签名 / IHDR / 非黑像素校验 | 参考 `src/tools/visual_verify.wang` |
| `src/demo3d.wang` | 玩法 + `run_demo` + 渲染接线 | 新代码 |

未使用 BlackEngine 的 GPU / Vulkan 路径；**无可选 GPU 分支**，因此无需 `vk.linked()` 保护。
若将来接入 GPU，必须显式保护 `if !vk.linked() { return; }`，且不得静默降级。

## 命令（仓库根目录，PowerShell）

```powershell
$w = "$env:USERPROFILE\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"

& $w check src\main.wang
& $w run src\main.wang                         # 解释器跑，落三张 PNG + 打印玩法/渲染证据
& $w build-bin src\main.wang --backend native --no-plugins -o build\demo3d
& .\build\demo3d\blackengine-demo3d.exe         # native AOT 跑（更快）

& $w test tests\demo_3d.test.wang -j 1           # 解释器套件
& $w test tests\demo_3d.test.wang -j 1 --native   # native 套件（见限制）
```

## 视觉证据

`build/shots/demo3d-start.png`（起始）、`demo3d-mid.png`（旋转/移动后）、
`demo3d-end.png`（目标命中后，得分 1）。尺寸 96x72，8-bit RGB PNG。
测试校验：三张 PNG 签名 + IHDR 尺寸（解释器快速路径）、起始帧 IDAT 完整解码后非黑像素 > 0、三帧 framebuffer 非黑像素 > 0、双跑 `frame_hash` 一致且三帧互不相同。
二次元断言：toon 色阶数恰为 4 / 3（`Anime3DToonLevel` 与 `Anime3DShade` 各扫 21 点）、
渲染 `toonBands>=3`、描边像素 > 0 且关闭描边后为 0、描边开关改变 hash、
调色板切换改变 hash、命中火花像素 > 0 且双跑一致。

`run_demo` 打印：`frames`、`score`、`triangles`、`hash_stable`、双调色板名、
`palette_hash_changed`、`toon_bands`、`outline_px`、`spark_px`、`rim_faces`、`spec_faces`、
三帧 `hash_*` 与 `png_*` 路径。

## Android APK 打包（[blocked] 本机未验证）

参考 wang 仓库 `scripts\build-apk.ps1`：

```powershell
& "$env:USERPROFILE\Desktop\Code\neko233-Projects\wang\scripts\build-apk.ps1" -Jdk "C:\path\to\jdk-17" -AndroidSdk "C:\Android\Sdk"
```

要求：JDK 17+、Android SDK `platforms;android-35` + `build-tools;35.0.0`。
脚本从 wang 仓 `examples\tour.wang` 构建 wasm playground，产出 `dist\wang-playground.apk`。
**它不是直接打包本 demo**：要把本 demo 装进 APK，需把 playground 的 wasm 入口替换为
`src\main.wang` 的 `wang build --target wasm` 产物（或改 `-SkipAssets` 后替换 assets）。
本仓库未打包 APK：**[blocked]** 本机无 JDK / Android SDK，未验证。
二次元渲染核心不依赖 GPU / fs，替换 wasm 入口后无需额外改动。

## adb + MuMu 视觉验收（[blocked] 本机未验证）

典型连接（MuMu 默认常为 7555，多开可用 7556 等）：

```powershell
adb connect 127.0.0.1:7555
adb devices
adb install -r dist\wang-playground.apk
adb shell am start -n com.neko233.wang.playground/.MainActivity
```

MuMu 侧需在「设置 → ADB」开启调试；若端口不同以模拟器显示为准。
**本机 MuMu / adb 未安装，以上命令未执行、未验证；不声称跑过模拟器。**
验收替代：离屏 PNG + 测试数字证据。

## 限制

- native AOT：[blocked] wang 1.0.0 AOT 不支持内建 `Math.Cos` / `Math.Sin`（实测 0 passed, 1 unsupported）；解释器套件为权威证据
- 描边为简化屏幕空间边缘检测，非 inverted hull，无抗锯齿
- PNG 为 stored DEFLATE（无压缩），只在测试 / `run_demo` 落盘，渲染核心不读 fs