# 将 Framework233 源码随游戏打包

要试玩点按、长按蓄力、按序连招和拾取，请用[技能训练场](skill-game.md)。下文的左右镜像是另一个最小示例。

Framework233 是可选业务代码，不是引擎、Editor 或模板的默认依赖。以下命令在 BlackEngine 根目录用 pwsh 7.5+ 运行，假定有同级的 Framework233-BlackEngine、Wang release CLI 和对应平台工具链。只构建自己信任的项目。

要在同一局对比项目内两版 InputMaskSwap，见 [Android 原生 A/B 预览](android-code-preview.md)。只需改 B 的项目副本，不用修改框架仓库。

## 已有 GPU 工程

先备份项目，使用框架自己的安装工具；代码已经复制过就不要再次 Install。后续在框架仓库查阅 `docs/upgrade.md` 的 Status、Upgrade 和 Rollback。

```powershell
$p='D:/Games/MyGame'
pwsh -NoProfile -File ../Framework233-BlackEngine/tools/framework.ps1 -Action Install -Project $p -DryRun
pwsh -NoProfile -File ../Framework233-BlackEngine/tools/framework.ps1 -Action Install -Project $p
```

在 `src/gameplay.wang` 顶部写 `import fw;` 即可使用。安装不会改动玩法。例如，需要左右镜像时，在 frame 入口将物理掩码转换为逻辑掩码：

```wang
const keys = fw.InputMaskSwap(physical, 1, 2);
Assert(keys >= 0);
```

这里 frame 的第三个参数改名为 physical，后续使用 keys。1、2 是[左右方向的位值](player-gamepads.md)，不是下标；两键同时按下仍会抵消。无效输入返回 -1，不应交给玩法。未启用这个示例的工程不反转。

## 从空目录试用

```powershell
$p="build/mirror-$([guid]::NewGuid().ToString('N'))"
pwsh -NoProfile -File tools/new-framework-game.ps1 -Template demo3d -Project $p
pwsh -NoProfile -File tools/player.ps1 windows -Project $p -GraphicsBackend d3d12
pwsh -NoProfile -File tools/player.ps1 android -Project $p
pwsh -NoProfile -File tools/player.ps1 web -Project $p -OutDir "$p-web"
node web/verify-framework.mjs "$p-web" "$p-evidence"
pwsh -NoProfile -File tools/player.ps1 ios -Project $p
```

也可换成 demo2d；如框架不在同级目录，创建时显式传 `-FrameworkRoot`。入口仍为 `assets/main.scene`。构建用 `-Project`，不要只传资源图。Web 验证需要 Node 能找到 playwright-core 和本机 Edge；加 `--abi-only` 仅测打包模块，不测 GPU。

## 构建边界

- 支持安装工具生成的单行声明：`[dependencies]` 下的 `fw = { path = "vendor/Framework233-BlackEngine" }`。打包读取项目内副本，不下载或依赖原框架仓。修改副本后重建；已经生成的玩家不受影响。
- 只暂存框架的单层 `src/*.wang` 和重建的最小清单。最多 512 个文件，每个 ≤4 MiB，合计 ≤16 MiB。拒绝链接、框架钩子、传递依赖和外部 fw 路径。不转发任意第三方包、项目构建钩子或升级备份。这不是不可信代码沙箱。
- 框架代码变更不属于资源热更。在可信 Windows 工程用 **Code Live**（或 `-Launch -WatchCode`）监听项目及框架副本，Web 预览需手选本地候选。兼容的方法改动可保留当前局；变更字段、导入、文件集合或包版本须重开预览。发行包仍需重新构建。见[代码热更与拒绝恢复](native-gameplay-reload.md)。

## 复验

```powershell
pwsh -NoProfile -File tools/test-stage-framework.ps1 -Framework ../Framework233-BlackEngine
pwsh -NoProfile -File tools/test-framework-project.ps1
pwsh -NoProfile -File tools/test-reload-schema.ps1
pwsh -NoProfile -File tools/windows/test-framework-game.ps1 -GraphicsBackend d3d12 -VerifyInstall
pwsh -NoProfile -File tools/windows/test-framework-game.ps1 -GraphicsBackend wgl -VerifyInstall
pwsh -NoProfile -File tools/android/verify-mumu-framework.ps1 -Instance 0
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -Framework
pwsh -NoProfile -File tools/test-apple-bridge.ps1 -Framework -Sprites
```

项目测试创建隔离副本，用解释器和 native 跑两套模板，再仅修改项目内框架，验证修改前后的暂存结果不同。Windows 与 MuMu 安装探针只测 3D，使用独立测试应用，结束时卸载。MuMu 要用空闲实例，会向实例发送滑动和点击。Windows 查看 summary.json、frames.json；MuMu 查看 report.json、touch.log 和 pixels.json。

本机已测 Windows x64 的 D3D12/WGL、MuMu x86_64 和 Edge 硬件 WebGPU（2D、3D）。Apple 仅完成 2D/3D 源码导出和 Windows MSVC 的 C ABI 验证，不代表已编译 Swift、运行 Metal 或签名安装。此示例不证明所有框架模块、ARM 真机或实体手柄均已验证。
