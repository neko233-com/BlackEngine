# Player：世界粒子与 Canvas

适用于 Demo3D / Demo2D 的 GPU gameplay 工程。Windows 的 Wang Embed Player 暂不支持启用粒子的工程。Android 使用 Vulkan，Web 使用 WebGPU。iOS 导出包含 Metal 实现，尚无真机验证。以 **Tools → Particle Inspector…** 打开编辑器面板，选中 **Enable particles**，保存后重新 Play。3D 默认在世界中发射，需盖在画面上时勾选 **Canvas**；2D 仅允许 Canvas。检查器可用同一个 Wang 发射器预览前 120 步，但这是发射器局部视图。查看实际遮挡和位置需要运行游戏。

需要在运行中修改时，先确保第一次构建启用了粒子，再使用 [BPK4 粒子热更](live-particle-settings.md)。也可以直接在项目中新建 `assets/particles.json`：

```json
{
  "format": "blackengine.particles/1",
  "enabled": true,
  "canvas": false,
  "seed": 233,
  "count": 48,
  "life": 48,
  "interval": 24,
  "x": 0,
  "y": 1000,
  "z": 0,
  "rgb": "FFB84D"
}
```

文件须为 UTF-8 无 BOM，1–4096 字节，字段必须齐全且唯一，大小写敏感。不接受未知键、数字字符串、小数或越界值。缺少文件或配置有效且 disabled 时，构建不引入该发射器和附加 GPU pass。

| 字段 | 含义 |
|---|---|
| enabled / canvas | JSON 布尔值；2D 即使停用也要求 canvas 为 true |
| seed | 1–2147483646，决定散布序列 |
| count | 每批 1–4096 个；总容量 4096，同一 tick 先回收过期项再截断超额新粒子 |
| life / interval | 各 1–3600 逻辑 tick，首批在 tick 1，后续在 1 + n × interval |
| x / y / z | 各为 −1000000 到 1000000 的整数，1000 = 1 单位。X 右、Y 上。Canvas 原点为屏幕中心，1000 = 100 像素，忽略 Z |
| rgb | 六位十六进制 RGB，无 # |

上例在 tick 1、25、49 发射。tick 49 首批已过期，仍有 96 个活跃粒子。世界空间用游戏相机投影、远到近排序、测试不透明物体深度，不写深度。Canvas 按屏幕像素计算大小，不随相机运动，无深度测试。两者均为透明混合的实例化面片。随机、寿命、容量和时钟都由 [Wang 发射器](../src/particles/PlayerEmitter.wang) 与 [VFX1](vfx.md) 负责，不是 GPU compute 模拟。

## 时钟与生效边界

- 基准 60 Hz，遵循玩法倍率。手动单步只前进一帧。2D 按游戏实际消耗的帧数推进，升级选择、死亡和暂停时不发射。重绘、调整窗口和重建设备不推进时间。R 重新开始。单次最多 32 步，VFX1 总时钟上限 100000000。
- 只编译一个周期发射器。普通 Play 和各平台 Build 读取内置配置；仅启动游戏、重载玩法 DLL 或重开 Duo 单席都不会监听此文件。运行中的项目 Live 和签名 BE4 整组更新可替换参数。只有十项实际配置变化才重置发射器；只改速度或配色不重置。粒子不是游戏存档内容；恢复角色进度后从新的粒子时钟开始，不补发历史粒子。
- 同构建的本机双席按已确认输入推进，3D 姿态镜像从 P1 的时钟节奏与重置输入复现；没有传输全部粒子，也没有同步任意自定义特效事件。日志 `sync-vfx` 中 value 为网络 tick，renderer 中 vfx 和 hash 为表现 tick 和 VFX1 哈希。
- 这不是通用粒子节点编辑器，不提供多发射器、贴图材质或 UI 层级裁剪。十个数值写入签名目录头，不是独立的资源块或脚本。

## Android / iOS / WebGPU

三端使用相同的 Wang 源码和投影批次。Android APK/AAB 使用 JNI 直连本地库，不依赖 WebView；调试帧读回仅用于开发包的粒子探针。iOS 仅在启用时增加编译条件、桥接函数与 Particle.metal。Web 通过 Emscripten 编译 gameplay 模块，WebGPU 使用实例顶点缓冲；专用输出目录重打包为无粒子项目后会删除 particles.mjs。Web 本地玩法代码预览保留当前发射器；变更开发档的烘焙参数仍需新建开发档，与通过签名目录调整运行值是两条路径。

在引擎仓运行以下独立检查。Android 普通包检查需要 SDK / NDK、JDK、bundletool，使用开发证书，不代表上架。MuMu 测试要求空闲的模拟器桌面，只操作随机新包。Web 需要 Emscripten、Edge 和 Node 能解析的 playwright-core，不能把软件回退计作硬件通过。

```powershell
pwsh -NoProfile -File tools/android/test-particle-packages.ps1
pwsh -NoProfile -File tools/android/verify-mumu-particles.ps1
pwsh -NoProfile -File tools/ios/test-particles.ps1
pwsh -NoProfile -File web/test-particles.ps1
pwsh -NoProfile -File web/test-particle-reload.ps1
pwsh -NoProfile -File web/test-particle-reload.ps1 -Repack
```

iOS Windows 检查只在 MSVC 运行导出包的 C++ 实现。Mac 可加 `-RequireXcode` 做 Swift 类型检查和 Metal 编译。签名归档、设备安装与真机画面另验。MuMu 本机实际执行 x86_64，arm64-v8a 仅核验 ELF 和 JNI；不同设备像素不承诺完全相同。

## Windows 复验

在引擎仓库根目录用 PowerShell 7.5+、MSVC、Wang release 和硬件 GPU。以下 GPU 测试使用临时工程，不安装 MSI。联机测试会启动两份原生游戏。Live 测试需要一个新建的默认横屏 Demo3D gameplay 工程，且原工程尚无粒子文件。

```powershell
$env:WANG_EXE = (Resolve-Path ../wang/target/release/wang.exe).Path
& $env:WANG_EXE test tests/PlayerEmitter.test.wang
& $env:WANG_EXE test tests/PlayerEmitter.test.wang --native
pwsh -NoProfile -File tools/test-particle-settings.ps1
pwsh -NoProfile -File tools/windows/test-particle-pass.ps1
pwsh -NoProfile -File tools/windows/test-player-particles.ps1 -GraphicsBackend d3d12
pwsh -NoProfile -File tools/windows/test-player-particles.ps1 -GraphicsBackend wgl -Disabled
pwsh -NoProfile -File tools/windows/test-player-particles.ps1 -GraphicsBackend d3d12 -Sprites -Disabled
pwsh -NoProfile -File tools/windows/test-player-particles.ps1 -GraphicsBackend wgl -Sprites
pwsh -NoProfile -File tools/windows/test-d3d12-recovery.ps1 -Particles
pwsh -NoProfile -File tools/windows/test-sync-players.ps1 -GraphicsBackend d3d12 -Particles
pwsh -NoProfile -File tools/windows/test-sync-players.ps1 -GraphicsBackend d3d12 -Particles -CustomDuo
pwsh -NoProfile -File tools/windows/test-sync-players.ps1 -GraphicsBackend wgl -Particles -Sprites
pwsh -NoProfile -File tools/windows/test-game-reload.ps1 -Project PATH_TO_FRESH_DEMO3D -Particles
```

验证时区分模拟哈希与 GPU 像素哈希。相同输入、同驱动同后端重放应一致；不同后端对几何边缘的光栅化可能不同。先用同后端缺省或关闭粒子时的画面作对照，再判断粒子差异。

把同一模板、同一启用模式下的两个报告目录传给比较脚本（例如两个 Demo3D 的 world 子目录，而非 report.json 路径）。它会同时检查 BE2、BE3、22 个玩法和粒子状态，以及 960×540 的首帧和第 8、32、56 步读回。RGB 每通道平均绝对差须 ≤0.5，任一通道误差超过 4 的像素须 ≤0.1%。

```powershell
pwsh -NoProfile -File tools/windows/compare-renderers.ps1 -ParticleFrames -Wgl WGL_RUN/world -D3D12 DX12_RUN/world
```
