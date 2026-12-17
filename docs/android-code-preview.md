# Android：同一局切换两版 Wang 玩法

这是给开发者手测的**离线对照 APK**。A、B 都在打包时编译成原生库。切换不用重启进程，编辑第三版需要重新构建。不是文件监听、远程下载代码、线上补丁或存档迁移。

## 从已有项目开始

在 BlackEngine 根目录用 pwsh 7.5+、Wang release CLI 和 Android 原生打包工具链。只构建自己信任的源码。

```powershell
$env:WANG_EXE=(Get-Item ../wang/target/release/wang.exe).FullName
pwsh -NoProfile -File tools/player.ps1 android -PreviewOnly -Project D:/Games/A -CompareProject D:/Games/B
```

B 应是 A 的工作副本，保留 applicationId、demo2d/demo3d 模板、源码文件集、导入和类布局。可改函数实现，包括已安装的项目内 [Framework233](project-framework.md) 源码。A 决定分辨率、资源组、主场景、贴图、音频、粒子及速度；B 不替换这些内容。仅对照玩法，不比较场景或工程配置。查看命令末尾的 APK 路径和独立包名；同目录 comparison.json 记录项目 ID、模板、布局摘要、两份源码摘要及 APK SHA-256。

## 可直接复现：左右镜像

相邻目录需有 Framework233-BlackEngine 和对应模板。以下仅改动新建样例的 B 副本：

```powershell
$ErrorActionPreference='Stop'
$id=[guid]::NewGuid().ToString('N')
$dir="$PWD/build/try-ab/$id"
$out="$PWD/build/android-preview/$id"
[void][IO.Directory]::CreateDirectory($dir)
pwsh -NoProfile -File tools/new-framework-game.ps1 -Template demo3d -Project "$dir/A"
if ($LASTEXITCODE) { throw '创建 A 失败' }
Copy-Item -LiteralPath "$dir/A" -Destination "$dir/B" -Recurse
$path="$dir/B/vendor/Framework233-BlackEngine/src/input.wang"
$src=[IO.File]::ReadAllText($path)
$line='return keys + ((keys / a) % 2 - (keys / b) % 2) * (b - a);'
if ($src.Split($line).Length -ne 2) { throw '样例版本已变，请检查 InputMaskSwap' }
[IO.File]::WriteAllText($path,$src.Replace($line,'return keys;'))
pwsh -NoProfile -File tools/player.ps1 android -PreviewOnly -Project "$dir/A" -CompareProject "$dir/B" -OutDir $out
if ($LASTEXITCODE) { throw '对照构建失败' }
```

安装时只选择明确的测试设备，不要替换已有应用。可以拖入 MuMu 安装，打开 **BlackEngine A/B Preview**：

1. 青绿色 **A · Switch to B** 表示当前运行 A。向右拖，角色向左。
2. 点按钮，紫色 **B · Switch to A** 表示已切换。向右拖，角色向右。3D 样例中可再点拾取。
3. 再点切回 A。检查位置、分数、目标隐藏状态，继续向右拖，方向应恢复镜像。红色 Failed 表示仍在原版本，可重试。测试结束后按包名核对并卸载该临时应用。

## 边界与检查

- 自选输出必须是尚不存在的 build/android-preview/ 加 32 位小写十六进制 ID。应用 ID 为 com.neko233.codepreview.p〈前16位〉.b〈后16位〉。独立开发签名，不自动安装；禁止发行签名、AAB、更新源、打包探针等混用。普通 APK 无切换控件或第二个模块。
- 两个 ABI 各链接一个主库与固定的 libbevariant.so。按钮请求由 GL 线程在采样前处理。用 [BES1](interface-lock.md#460-可信开发会话--bes1) 做状态往返校验，试跑零 tick 并检查姿态，2D 还检查精灵批次；从原快照重新恢复后才交接。手柄、触控、渲染和音频仍归同一宿主。不是沙箱，不能撤销任意副作用，也不能保证原生崩溃、死循环或后续逻辑错误可回滚。
- MuMu 验收在指定的横屏实例上安装、启动、触摸并卸载独立包。阅读 build/comparison-checks/〈id〉/report.json、touch.log、pixels.json 和截图。x86_64 模拟器运行结果不等于 ARM64 真机。

```powershell
pwsh -NoProfile -File tools/android/test-code-preview.ps1 -Build
pwsh -NoProfile -File tools/android/verify-mumu-comparison.ps1 -Template demo3d -Instance 0
pwsh -NoProfile -File tools/android/verify-mumu-comparison.ps1 -Template demo3d -Invalid -Instance 0
pwsh -NoProfile -File tools/android/verify-mumu-comparison.ps1 -Template demo2d -Instance 0
pwsh -NoProfile -File tools/android/verify-mumu-comparison.ps1 -Template demo2d -Invalid -Instance 0
```

不带 -Build 只检查入口限制与源码配对。带 -Build 会对照普通 APK 与预览 APK 的 DEX、ELF、夜间启动场景、主场景及媒体。-Invalid 破坏 B 的试帧输出，验证拒绝后 A 仍能操作。

### 本机复验（2026-12-13）

24 项入口限制及双 ABI 包内容对照通过：build/comparison-tests/40ac53e624924bbfa803a42402d07c06。两份测试工程均有独立 Editor/toolbar.beui 和 toolbar.wang，普通与预览 APK 均未发现这些文件，DEX 和玩法原生库中也未发现测试标记。以下均为 MuMu 0，Android 15 x86_64，实装摘要匹配，测试后已卸载。每一行对应一次独立的对照运行，不把截图和 tick 计为独立案例。

| 模板 | 校验结果 | build/comparison-checks/ 下的证据 |
| --- | --- | --- |
| 3D | A→B→A，保留拾取结果和隐藏目标 | c2d0041fb0074fcf928db8dbbbbd12d5 |
| 3D | B 试帧失败，A 继续移动、拾取 | 1d5e78f365f0441591a1a5be12cfea86 |
| 2D | A→B→A，切回时 tick 305、分数 10、击败 1 | 451f12bdd628427b928e7ccdfb3fd4a5 |
| 2D | B 试帧失败，A 仍按镜像输入移动 | d4c61bca9b4c4d8fb87761517980ac99 |
