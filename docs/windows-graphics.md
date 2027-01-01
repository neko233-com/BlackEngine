# Windows 图形后端选择

Windows GPU Player 和独立项目预览只使用 Direct3D 12。打包支持 `auto`、`dx12`、`d3d12`，显式选择 WGL 会在工程暂存前被拒绝。设备创建失败时直接报告错误。此策略沿用现有项目 ID。参见 [Editor 中的游戏图形设置](editor-graphics-backend.md)。

Win32 宿主从 PE 资源加载 Wang WBC，并静态链接对应 Wang Release 的 Embed ABI 2。固定 tick、2D 精灵和 3D 位姿调用已通过无窗口桥接检查。EXE、MSI、真实 D3D12 呈现仍须在 Windows x64 上复验。项目粒子、嵌入 Editor Play、源码热重载和旧联机档案还需迁移。

Windows 的 2D、3D 游戏共用 D3D12 后处理。启用签名演出频道时，调色、淡出与字幕随同一代资源切换。详见[后处理](windows-post-volume.md)和[演出资源频道](project-signed-updates.md#演出资源频道)。

## 在 Windows x64 打包

需要 [Windows 编译工具链](windows-player.md)、Windows SDK 的 x64 fxc.exe 和支持 D3D12 feature level 12_0 的本地硬件。仅使用信任的游戏工程；如下示例均在 BlackEngine 根目录运行。

```powershell
$p = "build/dx-demo-" + [guid]::NewGuid().ToString("N")
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $p
pwsh -NoProfile -File tools/player.ps1 windows -Project $p -OutDir "$p/dx"
pwsh -NoProfile -File tools/windows/test-present.ps1 -GraphicsBackend d3d12 -Exe "$p/dx/BlackEnginePlayer.exe"
```

给打包命令加 `-VerifyInstall` 会在本机安装或升级该应用的 MSI，核对注册表、快捷方式、图标、程序与更新器哈希，并运行安装路径下的硬件探针。安装证据在 `build/windows/projects/<applicationId>/<version>-<build>/installed/`。对预设 demo2d 使用相同命令。

### 可选 4× 几何抗锯齿

Windows 3D gameplay 项目可显式使用 `tools/player.ps1 windows -Project <项目> -Msaa4` 请求 D3D12 4× 多重采样；不传开关保持原有单采样路径。此阶段不支持 2D、后处理、演出频道或粒子组合，传入不兼容选项会报错，不静默回退。设备必须支持目标颜色格式的多重采样 resolve，以及颜色和深度格式各自的 4× 质量级别；不支持时构建出的程序启动报错。

4× 颜色和深度目标需要额外显存，窗口改变尺寸时会重建；最终先 resolve 到单采样交换链，再绘制 HUD。MSAA 改善几何边缘覆盖，但不会生成 mipmap、改善纹理细节或替代高 DPI UI，也不保证消除时间闪烁。不同 GPU、分辨率、设备丢失及性能应单独验证；此选项不构成 Windows 发行资格。

## 命令与复验

```powershell
# 真实硬件、颜色插值、D32 遮挡与交换提交顺序。
pwsh -NoProfile -File tools/d3d12/probe.ps1
# 参考场景；也可指定 -Scene 或 -Graph。
pwsh -NoProfile -File tools/player.ps1 windows -GraphicsBackend d3d12 -ReadbackOnly
# 工程使用正常入口约束；不执行项目源码，不启动安装或连接更新源。
pwsh -NoProfile -File tools/player.ps1 windows -GraphicsBackend dx12 -ReadbackOnly -Project ../BlackEngine-Projects/StudioMain -AssetGroup main
# 无窗口检查选路和失败分支。
pwsh -NoProfile -File tools/windows/test-graphics.ps1
# Windows x64 D3D12 诊断支持验证 main → night → main。
pwsh -NoProfile -File tools/windows/test-graphics.ps1 -Hardware
# 正式游戏验证已签名的剧情镜头、后处理、淡出与字幕。
pwsh -NoProfile -File tools/windows/test-presentation-render.ps1
```

仅在 -ReadbackOnly 成功时查看新建的 build/d3d12-scene-*/report.json 和 scene.png。与 Windows PE 资源 303 比较 meshSha256，不能拿 EXE 哈希代替场景哈希。以相同 AOT 程序读不同 scene.bemesh，无须把图形 API 写进场景。诊断只接受受信任的本机烘焙数据。没有可见彩色像素或硬件、超时、无效投影均报错，绝不使用 WARP、软件光栅、WGL 或 VM 伪造成功。

## 正式包与诊断的边界

- [共享宿主](../tools/windows/emit-host.ps1)沿用 Wang 玩法、输入、BE2 场景、BE3 纹理、音频和 BPK 更新。构建脚本在临时目录生成平台 ABI。[D3D12](../tools/windows/emit-d3d12.ps1) 使用双缓冲 DXGI flip、每帧独立命令分配器和上传区、D32 深度、纹理数组与精灵实例化。提交中的资源保留到对应 fence。窗口尺寸变化先等待旧帧并释放旧 back buffer。
- [HLSL](../tools/windows/emit-hlsl.ps1) 用 SDK FXC 在构建期生成 VS/PS 5.0 字节码，随 PE 资源 305/306 打包，无直接运行时 D3DCompiler 依赖。材质、方位、光照、位姿和游戏相机由 GPU 计算。所有精灵后端统一在向下取整前加 1/8192 纹素，避免恰在整数边界的像素被不同 GPU 选到相邻纹素；仍限于本图块。
- `pwsh -NoProfile -File tools/windows/test-d3d12-player.ps1` 在两个全新玩法模板中检查 PE 着色器、依赖项、MSI 解包、运动、方向和颜色，不执行安装。比较脚本逐步对齐游戏状态和已保存 PNG 的 RGB，不比较交换链未显示的 alpha。图像误差限值为每通道平均绝对差 ≤0.5，单通道误差超过 4 的像素比例 ≤0.1%。这不是 GPU 性能测试。帧预算脚本 `tools/windows/test-frame-budget.ps1` 接受同样的 `-GraphicsBackend d3d12`，使用同一工程对比时核对 gameplaySha256。


- [策略入口](../tools/windows/graphics.ps1)把 API 名、版本、能力级别、输出表面和操作分开。auto 仅选择发布通路；显式 dx12 与 d3d12 指向同一实现。未注册的 dx13 和跨平台误选均在暂存之前拒绝。项目数据不决定脚本路径。
- [静态帧](../tools/d3d12/Scene.wang)直接读取原 BE2 二进制。用 CPU 做 VP 投影、宽高比和齐次裁剪，跳过行为头；GPU 做三角形光栅、深度及颜色插值。固定 240×180 RGBA8、D32_FLOAT、1024 字节行跨度。只显示静态几何基础色，不执行 actor 位移、贴图采样、灯光或动画，不能代替美术验收。
- [设备](../tools/d3d12/Probe.wang)通过 DXGI 选择首个满足要求的非远程非软件适配器，要求 feature level 12_0。直接调用系统 d3dcompiler_47.dll 编译固定的测试着色器；没有给 Wang Shader 加 HLSL/DXIL 后端。使用独立命令列表、资源屏障、5 秒 fence、GPU 回读及进程超时。每次单帧诊断重建资源，不是循环渲染的性能数据。

## 后续升级约束

同一 API 的能力增强先查设备能力再建管线。新 API 版本应新增明确的实现入口和测试，不把尚未实现的版本号映射为 D3D12。与 [Microsoft 的 D3D12 说明](https://learn.microsoft.com/en-us/windows/win32/direct3d12/important-changes-from-directx-11-to-directx-12) 一致，资源生存期、同步和驻留需要后端负责。

单机嵌入式 Play 的 [GPU 时间戳](player-transport.md#gpu-时间归属)测量清屏到最后绘制批次的时段，不是实际扫描输出时间；[批次回放](player-transport.md#原玩家批次回放)沿用原后端。两者都不同于静态诊断和固定帧预算测试。

仍需验证驱动级重置、多显卡与跨屏、双窗口长时间隔离、真实显示、跨设备 GPU 计时、显存峰值和首次管线创建卡顿。不得基于单一 GPU 或隐藏窗口帧耗时宣称 DX12 普遍更快。

## 运行中设备丢失

[呈现适配器](../tools/windows/emit-recovery.ps1)给已上传网格和纹理分配稳定 ID，保留 CPU 副本，释放时同步丢弃。每个纹理最多约 16 MiB，每个三角网格最多 8.25 MiB，切换期间新旧资源可能并存。正常绘制不再复制这些数据。设备创建尚未成功时不重试；已运行中收到设备移除、重置、挂起或失败的设备状态，才释放旧交换链并在同一 HWND 上重建。保留活动版本和已成功暂存的更新资源，不重读损坏的磁盘包。只重试中断的上传或绘制一次，不重新执行 Wang 输入、音频或游戏逻辑。重建可能暂停一帧。

不切换到软件或 WGL。记录 `d3d12-recovered`；恢复过程失败或 30 秒内第三次移除会记录 `d3d12-recovery-failed` 并非零退出。普通验证错误和未确认设备丢失的超时仍直接报错。

```powershell
pwsh -NoProfile -File tools/windows/test-d3d12-recovery.ps1
pwsh -NoProfile -File tools/windows/test-d3d12-player.ps1
```

第一条用独立的 Recovery.exe，在命令提交、队列 Signal 后通过 [ID3D12Device5::RemoveDevice](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12device5-removedevice) 移除本进程自己的设备，经过真实 fence 检查。对照组和故障组用同一 PE；逐步核对游戏状态、帧摘要、更新与损包回退。连续失败和超出预算时必须非零退出。不是拔卡或系统驱动重置。第二条检查普通包不含故障开关。另见 [Windows 双后端输入回放矩阵](windows-replay-matrix.md) 和 [WGL 窗口抓取](windows-wgl-capture.md)。
