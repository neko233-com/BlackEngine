# SceneProof 固定镜头验收

默认画布为 1920×1080 Full HD。2D 使用 Demo2D 的玩法与镜头，另绘制原创星盘、角色和战斗物件。3D 直接调用 Demo3D 模板的软光栅器。验收范围为离线图像和回放。GPU 窗口、实体显示和实时帧率待验。独立仓库的复验见下文。

## 从仓库根目录运行

用 PowerShell 7.7+ 运行。先检查两个入口，再运行 VM 和原生单元。以下示例生成一帧 3D 图，从临时目录读回。重画 2D 时，分别传入 `@('2d')` 和 `@('--fhd-2d')`。

```powershell
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$w = Get-Wang
$root = $PWD.Path
$entry = 'examples/SceneProof'
$lease = New-BeRunCache
try {
    $base = $lease.FullName
    $tests = "$entry/Compare.test.wang"
    Invoke-BeProcess $w @('check',"$entry/main.wang",'--ownership') 45 -SlotWaitSeconds 30
    Invoke-BeProcess $w @('check',$tests,'--ownership') 45 -SlotWaitSeconds 30
    $suite = @('test',$tests,'FullHdSurface','--strict','-j','1')
    Invoke-BeProcess $w $suite 45 -SlotWaitSeconds 30
    Invoke-BeProcess $w ($suite+@('--native','--native-cache-dir',"$base/native")) 60 -SlotWaitSeconds 30
    $options = @{ Wang=$w; Root=$root; ExtraArgs=@('--backend','native','--no-plugins')
        RequireOwnership=$true; TimeoutSeconds=65; SlotWaitSeconds=30 }
    $render = Invoke-BeBuildBin @options -Entry "$entry/main.wang" -OutDir "$base/render"
    $verify = Invoke-BeBuildBin @options -Entry "$entry/Compare.wang" -OutDir "$base/compare"
    Push-Location $base
    try {
        Invoke-BeProcess $render.Exe.FullName @('3d') 60 -SlotWaitSeconds 30
        Invoke-BeProcess $verify.Exe.FullName @('--fhd-3d') 60 -SlotWaitSeconds 30
    } finally { Pop-Location }
} finally { Close-BeRunCache $lease }
```

`--fhd-3d` 读取工作目录中的 `build/scene-proof/3d-fhd.png` 和同名 `.txt`，用解码后的 RGBA 校验记录、重放相机数据，并对比两块地砖各自的两个投影重心。取样先检查深度裁剪和平面边界，再转为整数，避免把屏幕外半个像素截为首行或首列。记录必须与同一次渲染匹配。`--fhd-2d` 对应读回 2D 帧。需要历史画布时，显式传 `hd` 或 `4k` 给渲染入口。

M4 使用当前 Wang Release 通过新增 Full HD 画布的 VM 与 native 用例。默认入口一次各绘制一帧并重读。2D 第 940 步的 RGBA CRC32 为 `143567961`。3D 第 24 步的 CRC32 为 `1696907534`，提交 178 个三角形、154 个有覆盖，共 795596 个覆盖样本。25、31 号地砖两侧各自同色，RGB 分别为 `#1A2038` 和 `#ABAAA7`。

## 独立示例复验

两仓默认远端分支均为 `master`。用同一 Wang Release 检查原始入口，2D 和 3D 分别通过 2、8 个模块的严格所有权检查。2D 的确定性回放和 3D 的夕照镜头测试分别在 VM 与 native 通过。 [Demo2D a40f763](https://github.com/neko233-com/BlackEngine-Demo2D/commit/a40f763e66f90734555f62820201fc02b94b62ce) · [Demo3D f649377](https://github.com/neko233-com/BlackEngine-Demo3D/commit/f649377629d232f8023ee202565cb12f7f3a7389)

从 3D 原仓的 `ScenarioStates()` 取第 24 步，向原仓夕照渲染器 `anime.Review` 传入 1920×1080，偏航 0.32，得分 0。原生离线输出有 2,073,600 个非黑像素，左上 80 行中有 61 处相邻行颜色不同。PNG 重读的 RGBA CRC32 为 `2523288200`。

独立 Demo3D 本地候选在正常 `Step` / `Render` 路径重现快速绕镜头时的地砖斜向高光接缝。地砖的两个三角形现在使用同一视角采样点。第 12 tick 的 1920×1080 原生软件离屏使用 0.32 弧度偏航，暗砖两半均为 RGB24 `1712184`，亮砖两半均为 `11250343`。PNG 回读 CRC32 为 `2573169874`，VM/native 各通过 3 项相关用例。窗口和 GPU 呈现待验。

独立 Demo3D 的正常玩法回放从默认初态移动、绕镜头并拾取两枚晶石。第二次拾取在原生软件离屏 1920×1080 对照中，新目标附近有 48 个火花变化像素，旧目标区为 0。两枚晶石各计一次分，PNG 回读 CRC32 为 `875263272`。VM/native 各通过 3 项相关用例。窗口和 GPU 呈现待验。

从 BlackEngine 仓库根目录复验高光回归。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Push-Location ../BlackEngine-Demo3D
try {
    Invoke-BeProcess $wang @('test','tests/demo_3d.test.wang','FastOrbitKeepsEachFloorTileInOneSpecularBand','--strict') 120
    Invoke-BeProcess $wang @('test','tests/demo_3d.test.wang','FastOrbitKeepsEachFloorTileInOneSpecularBand','--strict','--native') 120
} finally { Pop-Location }
```

独立 Demo3D 本地候选现有 `src/DuskFrame.wang` 作为可复验入口。Wang Release `D8DD0DF14D20` 的原生单帧复验得到同一 CRC32。显式输出路径已有文件时，入口在绘制前退出。

独立 Demo2D 本地候选以 `a40f763` 为基线。Wang Release `D8DD0DF14D20` 下，使用 `Math.Abs` 后 VM 和 native 均选中同一第 355 tick，画面为夕照全景，含 4 个敌人、1 枚弹及 2 颗宝石。原生单帧入口直接采样 1920×1080，回读 RGBA CRC32 为 `3913877255`，有 877,060 像素与 320×180 最近邻放大不同。已有同名 PNG 时返回错误。独立候选的正式发布和实时窗口另验。

独立 Demo2D 的紧凑场景修复邻近敌人之间的上色覆盖。在镜头已偏移的普通 `Render` 路径，后绘制敌人此前多画一行，将相邻角色边缘像素从 RGB24 `7869460` 改为 `16747610`。统一遮罩与上色的身体高度后，该像素保留 `7869460`，可见身体末行仍正常上色。VM/native 各通过 3 项，本轮复用夕照 Full HD 证据。

独立 Demo2D 的紧凑场景在左上边界避让玩家。正常回放连续 100 步左上到达 `(16,16)`、镜头 `(0,0)`，HUD 移至底部，头部采样保留角色色 `9886975`。向下再走 16 步时，镜头仍在上边界，HUD 恢复顶部。当前 Wang Release 严格检查通过，定向 VM/native 各 1 项。未重绘独立夕照画面，实时窗口待验。

### 对照旧版 HUD 和太阳

此项使用 1280×720 的历史画布。将上例渲染参数设为 `@('3d','hd')`，再用以下三行读回。如果保有相同镜头、地砖高光已修复、旧 HUD 为 30×13 的历史帧，确保 `$root/build/scene-proof` 保留这张图及同名记录，RGBA CRC32 应为 `660264544`。

```powershell
Copy-Item -LiteralPath "$root/build/scene-proof/3d-hd.png" -Destination "$base/build/scene-proof/3d-baseline-hd.png"
Copy-Item -LiteralPath "$root/build/scene-proof/3d-hd.txt" -Destination "$base/build/scene-proof/3d-baseline-hd.txt"
Invoke-BeProcess $verify.Exe.FullName @('--hd-diff') 60 -SlotWaitSeconds 30
```

### 1280×720 M4 复验记录

Wang Release SHA-256 为 `889B115949EF5A4DE608BC3AD17C4F1A638FDF79FE5CF24C976093BC6E6C16BA`。当前模板以两份清单为准，见 [Demo2D](../../templates/sources/demo2d.sha256)、[Demo3D](../../templates/sources/demo3d.sha256) 和 [模板引脚](../../tools/templates.ps1)。[相机与 HUD 测试](Compare.test.wang) 在 VM 和 native 各通过 6/6。两端的 2D 第 940 步与 3D 第 24 步状态、镜头摘要逐字一致。只有 native 执行整幅图的绘制和读回。

| HD 取景 | 当前 RGBA CRC32 | 对照结果 |
|---|---:|---|
| 2D | 3065032053 | PNG 与镜头记录均与历史帧逐字节相同 |
| 3D | 2583509454 | 三次独立渲染的 PNG SHA-256 均为 `F617235042FCF537B923D7ABAE401342BB9E707FD2A7543393EFF6F69B780340` |

3D 仍提交 178 个三角形，154 个有覆盖，计 353646 个覆盖样本。25、31 号砖两侧分别为 `#1A2038`、`#ABAAA7`，无斜向色差。用更早、修复前的正确 CRC 和旧图反验，25 号砖被拒绝，两个 RGB 值为 1712184 和 10987425。

与旧 HUD 基线相比，计分框变为 120×52。按 [DrawHud 和 DrawSky](../../templates/sources/demo3d/src/Anime3d.wang) 核对计分框与角标的实际颜色，两代 HUD 的 7224 个像素并集中有 7038 个变化。HUD 外的 11411 个变化全部匹配以 (960,144) 为中心、半径从 6 增至 60 的太阳及单像素描边。对照按圆盘、右侧与下方邻点的边界和实际 RGB 归类。其余变化为 0。这个数字只描述这一组帧，普通读回不要求其他版本与它一致。

## 历史 HD 和 4K 离线记录

下列为先前结果。当前验证未重新运行 4K。`Compare --3d`、`--2d` 和 `--files` 保留原有双分辨率对照入口。

历史基线使用 Wang 编译器 SHA-256 `03b13b7fce14aa8dcb885f1dd7283398a343373bad7e7c9a5be1e27047709071`。模板来源分别为 Demo2D `f60e3906` 和 Demo3D `f9b541a4`。当时的 2D 回放与 3D 复测使用本机兄弟目录的 release 编译器 SHA-256 `96aa75966902e8d2740d054ad59ccb0f0fab4c215eaea25513309c7978dfb95c`。当时修复后主仓 Demo3D 的 13 项文件清单 SHA-256 为 `f1c7cfc16ba6cc5a98e117983a2a5b48f8d7f48ee72054664d6bdd3709284ecf`，见 [清单引脚](../../tools/templates.ps1)。两组 VM 与 native 状态和镜头摘要一致。仅 native 执行大图渲染与回读。

| 取景 | HD 1280×720 RGBA CRC32 | 4K 3840×2160 RGBA CRC32 | 4K 每 3×3 块左上与中心异色数 |
|---|---:|---:|---:|
| 2D 历史图复读 | 3065032053 | 1232866267 | 115579 / 921600 |
| 3D 修复前 | 4174439768 | 1829319307 | 41872 / 921600 |
| 3D 修复后 | 660264544 | 2550025700 | 41421 / 921600 |

`Compare.wang --3d` 解码两张 3D 图，按尺寸、RGBA 校验值和重新回放的状态检查记录。`--files` 还要求用同一渲染入口传 `2d` 生成两档 2D 图。异色块可排除整图三倍最近邻放大，不能独立评价美术。

### 2D

默认种子 20261211，60 Hz 第 940 步，左上角 (39, 54)，视野 160×90 世界单位。两档每单位分别采样 8 和 24 像素。安全边距内有 3 个敌人、1 枚弹和 2 颗宝石。模板原版把角色取整后画入小掩码，详见 [Anime.wang](../../templates/sources/demo2d/src/Anime.wang)。[Orrery](Orrery.wang) 改用连续坐标和输出像素覆盖率。这里只验单个战斗画面，未接入交互或完整 HUD。

第 30 步首次刷怪时，旧归一化函数对两个负数求绝对值。此版 VM 在 `if (v < 0.0) { return -v; }` 中对 `float64` 参数 `-45.0` 返回了 `0.099609375`，native 返回 `45.0`。第 940 步 VM 击杀数因此从预期 10 偏至 6。[Demo2D](../../templates/sources/demo2d/src/main.wang) 现用 `Math.Abs`，首个敌人的曼哈顿位移恢复为 0.25。[原第 940 步断言](Encounter.wang#L61) 未改，VM 和 native 均得到 RNG 1437702968、10 击杀、等级 2。编译器本身的浮点取负问题仍待修复。

[Demo2D 六项清单](../../templates/sources/demo2d.sha256) SHA-256 为 `a97d28645abc7db79a91dcd49442bc96ea854e656778edae9692176d885a0957`。对 `Compare.wang` 执行 `check --ownership` 的 8 条诊断清零，模板自身入口和测试也通过严格检查。模板 7 项测试在 VM、native 各通过 7 项，三个 160×90 RGB8 PNG 的 SHA-256 逐一相同。SceneProof 的 HD、4K 使用独立绘制路径，当时用原图核对回放和 CRC，未重新渲染。

### 3D

第 24 步，偏航 0.32 弧度，俯角 0.46 弧度，半径 7.2，垂直视场角 58°。两档均提交 178 个三角形，154 个有覆盖。角色方块与最近的目标重叠，角落计分框仍为 30×13 像素。

[Anime3d.AddQuad](../../templates/sources/demo3d/src/Anime3d.wang) 让同一平面的两半共用对角线中点计算观察方向，保留各自的法线和深度。原来按三角形重心计算时，36 块地板中有 2 块的两半跨过 0.82 高光阈值，两个分辨率都能看到斜线。`CheckHighlights` 按旧算法定位这两块，在最终 PNG 上对照各自两个投影重心。两档中 25 号地板的两半均为 `#1A2038`，31 号均为 `#ABAAA7`。断层从 2 条降到 0，两块之间仍保留 145 级红通道差值。另在临时目录用修复前 HD 图及其正确 CRC 搭配新 4K 图，验证器在 25 号地板按 RGB 不一致拒绝。此检查只覆盖固定镜头的采样点，未验证运动中的高光跳变。
