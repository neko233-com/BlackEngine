# Windows 编辑器预览：选择图形后端

在 **Windows GPU gameplay 工程** 上，构建、验证、播放、双开和 Live 默认选择 `d3d12`（硬件 DXGI）。兼容诊断可显式选择 `wgl`。此设置仅用于当前 Windows 会话。设备、着色器工具链或 GPU 验证失败会报错。软件模板使用自己的播放器。

这项设置只作用于游戏 Player。编辑器窗口、Scene 视口和 GPU 拾取仍通过 `wang-gui` 的 OpenGL 接口绘制。

在引擎根目录使用 PowerShell 7.5+，准备好 [Windows 图形工具链](windows-graphics.md)。下例路径必须是全新的目录，后续命令复用该目录：

```powershell
$project = "$PWD/build/preview-studio"
pwsh -NoProfile -File tools/templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay -Project $project
pwsh -NoProfile -File tools/templates.ps1 -Action Build -Project $project -GraphicsBackend d3d12
pwsh -NoProfile -File tools/windows/check-profiles.ps1 -Project $project -GraphicsBackend d3d12
pwsh -NoProfile -File tools/windows/test-profiles.ps1 -Project $project -GraphicsBackend d3d12
pwsh -NoProfile -File tools/templates.ps1 -Action Play -Project $project -GraphicsBackend d3d12
pwsh -NoProfile -File tools/live-graph.ps1 -Project $project -Launch -GraphicsBackend d3d12
pwsh -NoProfile -File tools/templates.ps1 -Action Verify -Project $project
```

- Build、Verify 和 Play 每次都走独立临时编译目录，执行真实 Player 的 GPU 探针，检查 PE 导入表。发布到同一工程的 `build/player/Game.exe` 和 `build/native-windows/` 时有单写锁。切换后保留的是最后发布的版本，快捷方式始终指向该 EXE，参数为 `--preview`。只有 Play 会自动开窗并等待结束。不会自动安装 MSI。
- Duo 在启动前需锁定同一个 Game.exe。能力校验沿用 `BEPROFILES1` 的 SHA-256 和应用 ID；在同一个只读文件句柄上检查实际 PE 后端，不信任旧日志或可编辑的后端标签。WGL 需要 OPENGL32；D3D12 需要 D3D12 和 DXGI；两者同时出现、后端与请求不符、摘要不符都会失败。成功时标准输出只有应用 ID。它检测误用旧构建，不是对不受信任程序的安全认证。
- 用 `test-profiles.ps1` 检查真实双进程：p1 / p2 各自有锁、存档和更新缓存；第二个同名实例、串档和损坏存档必须被拒绝。只给 p1 发布已签名的夜间资源，p2 仍显示白天；离线重启 p1 保留夜间。每个成功进程的日志都要有匹配的硬件渲染器。图形后端不是账号身份，不为切换后端删除用户进度。
- Live 只在 `-Project -Launch` 时接受该参数，不能搭配用户提供的 Player。每轮都是新的 `build/graph-preview/<session>/native/LivePlayer.exe`，并隔离密钥、更新源和运行缓存；资源烘焙缓存与后端无关。只有另传 `-WatchCode` 才启动本地代码监听，不给正式包加入代码加载器。

## 回归

```powershell
pwsh -NoProfile -File tools/windows/test-preview-backend.ps1 -Launch
pwsh -NoProfile -File tools/windows/test-graphics.ps1 -Hardware
```

首条在全新的 `build/windows/preview-graphics/<id>/` 下生成含空格和中文名的测试项目。省略 `-Launch` 仍需可用的 WGL 和 D3D12 桌面 GPU，但不弹出交互窗口；加上后依次检查 Play、Live、Live + WatchCode 三个真实窗口的呈现日志并正常关窗。双开探针用隐藏 HWND 读回真实帧，证据另存于 `build/windows/profiles/<id>/`（实际路径见 `duo.log`）。它验证桥接和 Windows Player，不代替编辑器菜单点击测试、安装验证或代码迁移回归。

本机 RTX 5070 Ti 回归：会话 `6ec38c6b3f2646c98fe16648ce1104af` 的默认 WGL Verify、显式 D3D12 Build 均成功；两个方向的错误后端复用和篡改过的能力标记均被拒绝。D3D12 档案会话 `a8230f126adf455a976837042406f53d` 的 6 个成功进程均通过硬件标记校验，首对并发账号 PID 95260、105984。Play、Live、Live + WatchCode 日志分别记录 PID 71424、37360、12744 完成 1920×1080 呈现并正常关闭；两个 Live 会话也记录第 1 代资源提交。
