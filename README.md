# BlackEngine

纯 Wang 写的 3D 游戏引擎。core + editor 双模块，Unity 式多模块划分，但**不是** Unity 兼容层：没有 `GameObject`/`MonoBehaviour`，没有 C# 运行时，没有场景图包袱。

- 语言：100% Wang（`*.wang`），仓库内零 C++/C#/Rust。
- 渲染：自带软件光栅器（透视投影、1/z 深度缓冲、背面剔除、方向光、阴影贴图）。真 GPU 后端（D3D12/Vulkan/Metal/WebGPU）是接口 + 显式报错，见下方矩阵。
- UI：官方默认 UGUI 级系统——Canvas/锚点/布局组/图集/合批/射线检测/事件，脏标记驱动，几何层压到 **1 个 draw call**。
- 平台：Windows x64 native 实测通过；其余平台按矩阵如实标注。
- 热更：Wang 语言自带 `.wanglib` + `hot var` 字段级状态迁移（未在本轮引擎里接线，`[planned]`）。

## 快速开始（全本地，无 CI）

```powershell
.\tools\be.ps1 status        # 环境与能力自检
.\tools\be.ps1 build         # native AOT 构建
.\tools\be.ps1 render demo   # 平台矩阵 + 一帧 3D 场景
.\tools\be.ps1 test          # 解释器套件 + native 套件
.\tools\be.ps1 pack          # dist\blackengine-<ver>-windows-x64.zip + SHA256SUMS
```

需要同机的 Wang 编译器：`C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe`（`cargo build` 产出）。

## 平台 × 能力矩阵

每格只有三种取值：`实测通过` / `未验证` / `[blocked] 原因`。

| 平台 | 图形后端 | 状态 | 编译需要 | 运行需要 |
|---|---|---|---|---|
| Windows x64 | 软件光栅（`soft`） | **实测通过** | Wang CLI（Cranelift，无 MSVC） | 无外部运行时 |
| Windows x64 | D3D12 | `[blocked]` 需 Wang 原生 FFI（AOT 拒 `extern fn`，无动态加载 DLL 机制） | — | — |
| Android | Vulkan | `[blocked]` 无 NDK 交叉工具链 + 无 FFI（`wang targets` 报 missing compiler） | NDK | — |
| iOS | Metal | `[blocked]` 无 Xcode 交叉工具链 + 无 FFI | Xcode | — |
| Web (wasm32) | 软件帧缓冲 | **能出确定性帧**（320×180 帧 hash 与 native 逐位一致），但端到端 17.42 s/帧 → 只可做校验，不可实时 | wasm 目标 | 浏览器/Node |
| Web (wasm32) | WebGPU | `[blocked]` wasm 宿主无 GPU 桥（`platform_open` 显式返回 `has_gpu=false`） | — | — |
| 微信小游戏 | 小游戏 adapter | `[planned]` 依赖 wasm + adapter，当前 wasm 实验性 | — | — |
| Switch (NX) | NVN | `[blocked]` 需 Nintendo NDA SDK，公开仓库拿不到头文件与工具链 | — | — |

"零依赖"口径：**运行时不依赖厂商运行时/SDK**（不是"不需要工具链"）。`soft` 后端产物是单个 exe，不依赖 MSVC 运行库、不依赖引擎源码目录。

## 能力状态（与代码一一对应）

| 模块 | 能力 | 状态 |
|---|---|---|
| `core/bmath` | Vec2/3/4、Mat4 列主序、透视/正交/look_at/TRS、Euler Z-Y-X | `[implemented]` |
| `core/scene` | Transform/Mesh/Material/Light/Camera/Scene、程序化 cube/plane/pyramid | `[implemented]` |
| `core/image` | RGB8 + float64 深度帧缓冲、rect fill、alpha blend、帧指纹 | `[implemented]` |
| `core/png` | PNG 编码（stored DEFLATE、纯 Wang CRC32/Adler32，无全局状态） | `[implemented]` |
| `render/raster` | 重心坐标光栅、1/z 深度、背面剔除、视口/包围盒裁剪 | `[implemented]` |
| `render/shade` | Lambert + ambient、按亮度缩放 packed RGB | `[implemented]` |
| `render/shadow` | 正交光空间深度 pass + 单纹素采样 | `[implemented]`；PCF/软阴影 `[planned]` |
| `render/pipeline` | `render_scene` + RenderStats（三角/像素/ms） | `[implemented]` |
| `ui/*` | 5x7 点阵字体 + 烘焙字形图集、脏标记合批、锚点布局、射线事件、控件集 | `[implemented]`；整屏总批次 = 1（含文字）；滚动列表、clip 矩形 `[planned]` |
| `platform/*` | 单接口 + 7 后端注册表，未实现显式报错 | `soft` `[implemented]`，其余见矩阵 |
| `editor/*` | Unity 式五区布局、Hierarchy/Inspector/视口/Console、场景存读 | `[implemented]`；Inspector 只读、gizmo 拖拽、Play 模拟 `[planned]` |
| `game/*` | 3D 平台跳跃样例（物理、金币、胜负、跟随相机、HUD） | 见 `docs/lane-notes/game.md` |
| 热更插件宿主 | `.wanglib` 装载 + 字段级迁移 | `[planned]`（语言侧已具备） |

## 实测数字（Windows x64, debug native AOT，可复跑）

| 项目 | 数字 | 复跑命令 |
|---|---|---|
| hub 640×360 一帧 | 43 ms（62 三角 / 46 绘制 / 140452 像素） | `.\build\be\blackengine.exe bench` |
| hub 320×180 一帧 | 16 ms | 同上 |
| cube 场景 640×360 | 24–27 ms（逐片元阴影 + 2×2 PCF） | `.\tools\be.ps1 render` |
| cube 场景 320×180 | 12 ms | 同上 |
| PNG 编码 640×360 | 270 ms（stored DEFLATE，为验证而生） | `.\scripts\bench.ps1` |
| UGUI 整屏 200 控件 640×360 | **5 ms，总批次 = 1**（几何 + 字形同一批） | 同下 |
| UGUI 整屏 200 控件 320×180 | **3 ms，总批次 = 1** | 同上 |
| 1000 控件布局 | 0.09 ms（5000 控件 0.49 ms，线性无 O(n²)） | `.\scripts\bench.ps1` |
| 编辑器整帧 | 59 ms 首帧 / 42 ms 复用帧 | `.\build\editor\blackengine.exe` |
| 马里奥 240 帧 | 6/6 金币、`status=win`、双跑 hash 逐位相同 | `.\build\mario\blackengine.exe --frames 240` |
| Web wasm 320×180 单帧 | 17.42 s（引擎内 setup 1849 ms + raster 3287 ms），hash 与 native 一致 | `node src\web\web_smoke.mjs build\wasm` |
| native AOT vs 解释器 | ~300 M ops/s vs ~0.33 M ops/s（约 900×） | — |

不变式断言（`.\scripts\bench.ps1` 会打印 PASS/FAIL）：几何批次恒为 1、5000 控件布局 < 6×1000、同场景双渲染 hash 相等、复用帧 hash 相等。全 PASS。

> 以上全部是 **debug** 构建。release 构建（Cranelift 优化级别更高）尚未测，数字应显著更好，但未经实测故不写入。


## 目录

```
src/core/      数学、场景数据、帧缓冲、PNG
src/render/    光栅、着色、阴影、管线、后端注册表
src/ui/        字体、图集、合批、事件、Canvas、控件
src/platform/  跨平台抽象 + 7 个后端（1 个能跑，6 个显式拒绝）
src/editor/    编辑器外壳 + 场景存读 + 无头运行器
src/game/      3D 平台跳跃样例
src/main.wang  hub 入口（平台矩阵 + 确定性帧）
tools/be.ps1   本地 CLI（build/test/render/pack/shots/status）
scripts/       build / test / pack / ppm2png
docs/          interface-lock（并行契约）、platforms、web、lane-notes
```

## 与 Wang 的关系

BlackEngine 是独立 Git 仓库，被 Wang 以 `git + tag` 依赖消费，**不做** wang 主仓库的 submodule。需要 Wang 0.1.x 的 Cranelift native AOT。

本轮为跑通引擎，向 Wang 提了 8 处真实修复（AOT math 浮点族、`List.join`、大字符串拼接、`sys.fs_seek`、跨模块结构体类型解析、`os.args()` 在 AOT 下丢参、watch 真实 mtime、AOT 全局状态不持久化），细节见各 `docs/lane-notes/*.md`。

## 设计约束

1. 每帧不新建大对象：帧缓冲预分配、跨帧复用。
2. 确定性：模拟是 `(state, dt)` 纯函数，同场景两次渲染 `frame_hash` 逐位相同。
3. 后端不静默降级：不支持就 `throw` 明确错误文本。
4. 宿主边界窄：OS/GPU 只经 `extern`/host 桥，核心不引入窗口/GPU 依赖。
