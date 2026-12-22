# 固定镜头的 HD 与 4K 对照

主仓用本机 Wang AOT 输出目标尺寸的离线 PNG。2D 复用玩法与相机，另绘制原创星盘、角色、战斗物件与血量。3D 直接调用主仓 Demo3D 模板的软光栅器，覆盖此次平面高光修复。这里的记录只适用于这些离线帧，未验证独立仓最新版本、GPU 窗口、实体显示器或实时帧率。

## 从仓库根目录运行

以下命令用 PowerShell 7.7+ 只复验 3D。未传尺寸时选 HD。每次写图覆盖 `build/scene-proof` 中对应的 PNG 和同名镜头记录。3D 模板保留全幅 RGB、深度和描边快照，4K 有效载荷仅这三项就约 443 MiB，另有运行时和 PNG 开销。请逐帧运行。

```powershell
. ./scripts/guard.ps1
$w = (Resolve-Path ../wang/target/release/$(if ($IsWindows) { 'wang.exe' } else { 'wang' })).Path
$entry = 'examples/SceneProof'
$name = if ($IsWindows) { 'blackengine.exe' } else { 'blackengine' }
$lease = New-BeRunCache
try {
    $base = $lease.FullName
    Invoke-BeProcess $w @('run',"$entry/Compare.wang",'--','--state-3d') 60
    Invoke-BeProcess $w @('build-bin',"$entry/main.wang",'--backend','native','--no-plugins','-o',"$base/render") 120
    Invoke-BeProcess $w @('build-bin',"$entry/Compare.wang",'--backend','native','--no-plugins','-o',"$base/verify") 120
    Invoke-BeProcess "$base/render/$name" @('3d','hd') 90
    Invoke-BeProcess "$base/render/$name" @('3d','4k') 90
    Invoke-BeProcess "$base/verify/$name" @('--3d') 90
} finally {
    Close-BeRunCache $lease
}
```

## M4 离线记录

历史基线使用 Wang 编译器 SHA-256 `03b13b7fce14aa8dcb885f1dd7283398a343373bad7e7c9a5be1e27047709071`。模板来源分别为 Demo2D `f60e3906` 和 Demo3D `f9b541a4`。此次 2D 回放与 3D 复测使用本机兄弟目录的 release 编译器 SHA-256 `96aa75966902e8d2740d054ad59ccb0f0fab4c215eaea25513309c7978dfb95c`。修复后主仓 Demo3D 的 13 项文件清单 SHA-256 为 `f1c7cfc16ba6cc5a98e117983a2a5b48f8d7f48ee72054664d6bdd3709284ecf`，见 [清单引脚](../../tools/templates.ps1)。两组 VM 与 native 状态和镜头摘要一致。仅 native 执行大图渲染与回读。

| 取景 | HD 1280×720 RGBA CRC32 | 4K 3840×2160 RGBA CRC32 | 4K 每 3×3 块左上与中心异色数 |
|---|---:|---:|---:|
| 2D 历史图复读 | 3065032053 | 1232866267 | 115579 / 921600 |
| 3D 修复前 | 4174439768 | 1829319307 | 41872 / 921600 |
| 3D 修复后 | 660264544 | 2550025700 | 41421 / 921600 |

`Compare.wang --3d` 解码两张 3D 图，按尺寸、RGBA 校验值和重新回放的状态检查记录。`--files` 还要求用同一渲染入口传 `2d` 生成两档 2D 图。异色块可排除整图三倍最近邻放大，不能独立评价美术。

### 2D

默认种子 20261211，60 Hz 第 940 步，左上角 (39, 54)，视野 160×90 世界单位。两档每单位分别采样 8 和 24 像素。安全边距内有 3 个敌人、1 枚弹和 2 颗宝石。模板原版把角色取整后画入小掩码，详见 [Anime.wang](../../templates/sources/demo2d/src/Anime.wang)。[Orrery](Orrery.wang) 改用连续坐标和输出像素覆盖率。这里只验单个战斗画面，未接入交互或完整 HUD。

第 30 步首次刷怪时，旧归一化函数对两个负数求绝对值。此版 VM 在 `if (v < 0.0) { return -v; }` 中对 `float64` 参数 `-45.0` 返回了 `0.099609375`，native 返回 `45.0`。第 940 步 VM 击杀数因此从预期 10 偏至 6。[Demo2D](../../templates/sources/demo2d/src/main.wang) 现用 `Math.Abs`，首个敌人的曼哈顿位移恢复为 0.25。[原第 940 步断言](Encounter.wang#L60) 未改，VM 和 native 均得到 RNG 1437702968、10 击杀、等级 2。编译器本身的浮点取负问题仍待修复。

[Demo2D 六项清单](../../templates/sources/demo2d.sha256) SHA-256 为 `a97d28645abc7db79a91dcd49442bc96ea854e656778edae9692176d885a0957`。对 `Compare.wang` 执行 `check --ownership` 的 8 条诊断清零，模板自身入口和测试也通过严格检查。模板 7 项测试在 VM、native 各通过 7 项，三个 160×90 RGB8 PNG 的 SHA-256 逐一相同。SceneProof 的 HD、4K 使用独立绘制路径，本次用原图核对回放和 CRC，未重新渲染。复验时在上方 `try` 块内、编译完成后执行以下命令。若缺少原图，先将两条渲染命令的 `3d` 改成 `2d`。

```powershell
Invoke-BeProcess $w @('check',"$entry/Compare.wang",'--ownership') 45
Invoke-BeProcess $w @('run',"$entry/Compare.wang") 60
Invoke-BeProcess "$base/verify/$name" @('--2d') 90
```

### 3D

第 24 步，偏航 0.32 弧度，俯角 0.46 弧度，半径 7.2，垂直视场角 58°。两档均提交 178 个三角形，154 个有覆盖。角色方块与最近的目标重叠，角落计分框仍为 30×13 像素。

[Anime3d.AddQuad](../../templates/sources/demo3d/src/Anime3d.wang) 让同一平面的两半共用对角线中点计算观察方向，保留各自的法线和深度。原来按三角形重心计算时，36 块地板中有 2 块的两半跨过 0.82 高光阈值，两个分辨率都能看到斜线。`CheckHighlights` 按旧算法定位这两块，在最终 PNG 上对照各自两个投影重心。两档中 25 号地板的两半均为 `#1A2038`，31 号均为 `#ABAAA7`。断层从 2 条降到 0，两块之间仍保留 145 级红通道差值。另在临时目录用修复前 HD 图及其正确 CRC 搭配新 4K 图，验证器在 25 号地板按 RGB 不一致拒绝。此检查只覆盖固定镜头的采样点，未验证运动中的高光跳变。
