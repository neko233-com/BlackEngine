# be.platform — 平台 × 能力矩阵

状态口径与 `docs/interface-lock.md` §6 一致。每格只允许三种取值：

- `实测通过`：本机命令实跑通过，证据见下方验证记录。
- `未验证`：代码或桩存在，但本机无环境跑过。
- `[blocked] 原因`：被缺失的 Wang/OS 能力卡住，必须写出具体缺口。

本机事实（2026-12-10，Windows x64）：`wang targets` 实测 android / iOS / macOS 均报
`missing compiler (cross C compiler)`，只有 windows ready。Wang 的 `extern fn` 仅在解释器经
`Host::call_extern` 可用；AOT 代码生成遇到 extern 显式报错，也没有通用 FFI / 动态加载原生
DLL 的机制。

## 1. 后端总览（三列证据）

| 后端 | 目标 / GPU API | 状态 | 编译需要什么 | 运行需要什么 | 本机能否实跑 |
|---|---|---|---|---|---|
| `soft` | Windows x64，软件光栅（纯 Wang） | 实测通过 | Wang 工具链（解释器或 Cranelift native AOT） | 无厂商运行时；帧缓冲为纯 Wang 列表，PNG 由内置编码器落盘 | 实测通过：`build-bin --backend native` 产物跑通，落 `build/shots/platform-soft.png` |
| `d3d12` | Windows x64，D3D12 + DXGI | `[blocked]` Wang AOT 拒绝 `extern fn`，且无原生 FFI；无法绑定 d3d12.dll / dxgi.dll | MSVC 工具链 + D3D12/DXGI 头文件与导入库；Wang 原生 FFI 落地 | D3D12 显卡驱动 / 运行时 | `[blocked]` 本机不可实跑：缺 Wang 原生 FFI，open 显式报错 |
| `vulkan` | Android ARM64，Vulkan | `[blocked]` 无 NDK 交叉工具链 + 无原生 FFI | Android NDK 交叉编译器 + Vulkan 头；Wang 原生 FFI 落地 | Android 设备 / 模拟器 + Vulkan 驱动 | `[blocked]` 本机不可实跑：`wang targets` 缺 NDK 编译器 |
| `metal` | iOS ARM64，Metal | `[blocked]` 无 Xcode 交叉工具链 + 无原生 FFI | Xcode / iOS SDK 交叉编译器；Wang 原生 FFI 落地 | iOS 设备 / 模拟器 + Metal 驱动 | `[blocked]` 本机不可实跑：`wang targets` 缺 Xcode 编译器 |
| `webgpu` | wasm32 浏览器，WebGPU | `[partial]` 仅 wasm 软件帧缓冲路径可跑；GPU 桥缺失 | wasm32 目标（当前 experimental）；宿主 WebGPU 适配器绑定桩 | 浏览器 WebGPU 设备 / 交换链 | 未验证 GPU 路径：本机未跑 wasm 产物；软件路径只能随 wasm 产物运行 |
| `wechat` | 微信小游戏 | `[planned]` 依赖 experimental wasm 构建 + 小游戏 adapter | wasm 工具链 + 小游戏 canvas/触摸适配层 | 微信小游戏运行环境与适配器 | `[blocked]` 本机不可实跑：adapter 与 wasm 构建均未落地 |
| `switch` | Nintendo Switch (NX)，NVN / GLES | `[blocked]` 需 Nintendo NDA SDK，公开仓库拿不到头文件与工具链 | NDA SDK 头文件、库与交叉编译器 | Switch 开发机 / 主机环境 | `[blocked]` 本机不可实跑：仅接口骨架，无任何可运行表述 |

## 2. 能力矩阵

能力口径：`compute` = GPU 计算着色器；`rt_shadow` = GPU 阴影渲染目标；`window` = 真实原生窗口；
`input` = 指针/键盘/手柄输入会话。

| 后端 | 软件光栅 | GPU 渲染 | Compute | rt_shadow | 窗口 | 输入 |
|---|---|---|---|---|---|---|
| `soft` | 实测通过 | `[blocked]` 无 GPU 设备 | `[blocked]` 无 compute 通道 | `[blocked]` 阴影为 CPU 深度通道，非 GPU RT | `[blocked]` 无头面，无原生窗口 | `[blocked]` 无输入会话，poll_events 恒空 |
| `d3d12` | 未验证 | `[blocked]` 缺 Wang 原生 FFI | `[blocked]` 缺 Wang 原生 FFI | `[blocked]` 缺 Wang 原生 FFI | `[blocked]` 缺 Wang 原生 FFI | `[blocked]` 缺 Wang 原生 FFI |
| `vulkan` | 未验证 | `[blocked]` 缺 NDK 工具链 + FFI | `[blocked]` 缺 NDK 工具链 + FFI | `[blocked]` 缺 NDK 工具链 + FFI | `[blocked]` 缺 NDK 工具链 + FFI | `[blocked]` 缺 NDK 工具链 + FFI |
| `metal` | 未验证 | `[blocked]` 缺 Xcode 工具链 + FFI | `[blocked]` 缺 Xcode 工具链 + FFI | `[blocked]` 缺 Xcode 工具链 + FFI | `[blocked]` 缺 Xcode 工具链 + FFI | `[blocked]` 缺 Xcode 工具链 + FFI |
| `webgpu` | 未验证（仅 wasm 软件路径） | `[blocked]` 缺 wasm 宿主 GPU 桥 | `[blocked]` 缺 wasm 宿主 GPU 桥 | `[blocked]` 缺 wasm 宿主 GPU 桥 | `[blocked]` 缺宿主窗口绑定 | `[blocked]` 缺宿主事件绑定 |
| `wechat` | 未验证 | `[planned]` 依赖 adapter | `[planned]` 依赖 adapter | `[planned]` 依赖 adapter | `[planned]` 依赖 adapter | `[planned]` 依赖 adapter |
| `switch` | 未验证 | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK | `[blocked]` 缺 NDA SDK |

## 3. 验证记录（本机实跑）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\platform\*.wang
& $w check src\demo_platform.wang
& $w test . -j 4
& $w build-bin src\demo_platform.wang --backend native --no-plugins -o build\demo-platform
.\build\demo-platform\blackengine.exe
```

- 检查：platform 8 个文件 + demo 全部 `ok`。
- 测试：`result: 49 passed, 0 skipped, 0 failed, 49 total`，其中本车道 11 个用例。
- native 产物：7 个后端逐一打印能力表或显式错误；`soft` 真渲染一帧并落 PNG
  （`build/shots/platform-soft.png`，PNG 签名 `137 80 78 71`）。

## 4. 边界声明

- 本层不复制 Unity 概念：没有后端对象反射容器；后端选择是注册表按名字分发。
- 任何被 `[blocked]` / `[partial]` / `[planned]` 标注的后端，open 一律 `ok=false` 并带回显式错误
  文本；不存在静默降级到 `soft` 的路径。
- 软件回退若将来实现，必须单独立名为 `soft`，不得冒充 d3d12 / vulkan / metal / webgpu。
- 本层只读 `src/render/pipeline.wang`（软件光栅对接点），不修改 render / core / ui 任何文件。
