# CPU 电影镜头轨

[Cinematic.wang](../src/render/Cinematic.wang) 以绝对毫秒采样镜头，在现有 [CPU 管线](../src/render/Pipeline.wang) 上渲染 `scene.Scene`。调用者决定每帧的时间。暂停、倒放或跳转无需补跑中间帧。场景中角色与灯光的动画需要由调用者同步采样。

## 使用

在 `src/tools/` 下引入 `../render/Cinematic.wang`、`../core/Bmath.wang` 并分别命名为 `film` 和 `m`。以下代码使用已有场景 `sc` 与时间轴状态 `state`。

```wang
const r=film.create(320,180);
r.aspect=2.39;
const target=m.v3(0.0,1.0,0.0);
const first=film.key(0,m.v3(-1.0,1.2,6.0),target);
first.focus=2.5;
first.aperture=1.8;
Assert(film.add(r,first));
const push=film.key(1800,m.v3(0.5,1.6,4.0),target);
push.focal=42.0;
push.aperture=2.0;
push.ev=0.3;
Assert(film.add(r,push));
const reverse=film.key(2000,m.v3(1.0,1.5,-4.0),target);
reverse.cut=true;
Assert(film.add(r,reverse));
if !film.render_timeline(r,sc,state) { Panic(r.error); }
```

只在初始化时创建 `Rig`、添加关键帧。每次刷新可调用 `render_timeline` 或 `film.render(r,sc,ms)`，成功后读取 `r.output`。时间轴接口只读取 [TimelineState](../src/animation/Timeline.wang) 的 `time_ms`，由宿主调用 `TimelineAdvance` 控制速度、方向和循环。只需相机时调用 `film.seek(r,ms)`，读取 `r.camera`。若宿主自行渲染，可先定位，再把同一相机下的 RGB8 和深度写入 `r.raw`，最后调用 `film.develop(r)`。函数返回 `false` 时读取 `r.error`。

- 关键帧在 0 至 86,400,000 毫秒内严格递增，最多 4096 个。`add` 复制位置、目标与镜头参数。改动原对象不影响已添加的镜头。时间早于首帧或晚于尾帧时保持端点，负时间被拒绝。
- 相机向上为世界 Y，坐标绝对值不超过 100000，位置与目标的水平距离须大于 0.0001。默认使用按时间加权的三次 Hermite 曲线，镜头参数平滑缓入缓出。起点键设置 `smooth=false` 可使该段线性插值。目标键设置 `cut=true` 后，前一帧一直保持到切点，切点处直接切换，不跨切点取切线。曲线经过垂直或退化视角时定位失败。
- 感光面宽 36 mm。`focal` 取 8 至 300 mm，默认 35 mm。`set_fov(key,degrees,width/height,horizontal)` 以度为单位，宽高比用浮点数。水平模式传 `true`，垂直模式传 `false`，换算超出焦距范围时返回 `false`。相机最终使用完整渲染目标的垂直视场角。
- 每个场景单位按一米计算，`focus` 为沿视轴的对焦距离，范围 0.5 至 100000 米，默认取相机到目标的距离。`aperture` 为光圈值 f/0.7 至 f/32，传 0 关闭景深，插值使用光圈值的倒数。`ev` 在 −8 至 +8 档内，用 `2^(ev/2.2)` 近似调整 RGB8 亮度。若启用 `r.useVolume`，景深和曝光后继续执行 [后处理](../src/render/PostVolume.wang)，参数由 `r.volume` 提供。
- `aspect=0.0` 保留全幅，0.5 至 4.0 之间的比例会加上下或左右黑边。`guides=true` 在有效画面内绘制 90% 动作区与 80% 标题区，直接写入输出，交付成片时应关闭。黑边和安全线只改颜色。

## 成本与边界

`create` 接受宽 8 至 1920、高 8 至 1080，越界会触发 `Panic`。原图、输出图和两张后处理工作图跨帧复用，宿主持有的输出引用会随下一帧更新。现有渲染管线启用动态阴影时仍会分配阴影图。实时预览建议先用 native 320×180 观察帧耗时，按负载调整分辨率、景深、后处理与阴影。这里没有固定帧率保证。

景深按薄透镜弥散圆近似，读取光栅器的视轴距离倒数，深度清屏值 1.0 表示无穷远。模糊半径上限 8 像素，每像素最多 17 个颜色样本。前后景边界可能串色，单层深度不能恢复被遮挡区域。输出是软件 RGB8 图像，不含 HDR、运动模糊、视频编码或音频封装。

## 验收

在仓库根目录用 PowerShell 7.7+ 执行。[测试](../tests/Cinematic.test.wang) 覆盖视场角、切点、逆向定位、无效轨道、深度、曝光、画幅与重复渲染摘要。[单帧工具](../src/tools/CinematicFrame.wang) 使用同一组中庭网格，2500 毫秒处切换镜头，输出像素绘制计数与最终图像摘要。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/Cinematic.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','tests/Cinematic.test.wang','--strict','--native') 120
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @(
        'build-bin','src/tools/CinematicFrame.wang','--backend','native','--no-plugins','-o',$bin
    ) 300
    $exe = @(Get-ChildItem -LiteralPath $bin -File -Filter '*.exe')
    if ($exe.Count -ne 1) { throw 'Expected one native frame executable' }
    New-Item -ItemType Directory -Path build -Force | Out-Null
    Invoke-BeProcess $exe[0].FullName @('build/cinematic.png','1200') 120
    Invoke-BeProcess $exe[0].FullName @('build/cinematic-guides.png','2500','guides') 120
} finally {
    Close-BeRunCache $run
}
```

## 连续运动镜头基准

[CinematicBench.wang](../src/tools/CinematicBench.wang) 用同一台相机沿 0 至 4000 毫秒的路径横移、推拉和转移焦点。画幅固定为 640×360、2.39 遮幅，场景包含地板、两列方柱和金字塔，关闭阴影与安全线。四组共用场景、颜色与深度缓冲、后处理工作图。每组预热两帧后从头采样，全程不等待垂直同步，不打开窗口，不编码图像。

| JSON 字段 | 景深 | 泛光与暗角 |
| --- | --- | --- |
| `base` | 关闭 | 关闭 |
| `dof` | f/1.4 | 关闭 |
| `volume` | 关闭 | 开启 |
| `dof_volume` | f/1.4 | 开启 |

默认每组 100 帧，唯一可选参数为每组帧数，范围 2 至 240。传入 `8` 可快速检查流程，小样本的 P95 与 P99 都可能等于最大值。建议在空闲机器上用同一版本的 native 可执行文件重复测量。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @(
        'build-bin','src/tools/CinematicBench.wang','--backend','native','--no-plugins','-o',$bin
    ) 300
    $exe = @(Get-ChildItem -LiteralPath $bin -File -Filter '*.exe')
    if ($exe.Count -ne 1) { throw 'Expected one benchmark executable' }
    Invoke-BeProcess $exe[0].FullName @('100') 480
} finally {
    Close-BeRunCache $run
}
```

程序输出一行 JSON。每组的 `frame_ms` 保留按时间排列的实际帧耗时，`elapsed_ms` 为连续采样总耗时，`fps` 为总帧数乘 1000 除以总毫秒数。`mean_ms` 为算术平均值。将帧耗时升序排列后，`p95_ms` 与 `p99_ms` 分别取序号为 ⌈0.95 × 帧数⌉ 和 ⌈0.99 × 帧数⌉ 的值，序号从 1 开始。计时使用毫秒时钟，发现时钟倒退会终止。

`first_hash` 与 `frame_hash` 分别取 0 毫秒及 4000 毫秒的成片，单独在计时区间外计算。后处理自身的 `volume_render` 会逐帧计算全图摘要，该开销保留在开启后处理的两组耗时中。时间轴的采样间隔与机器实际耗时独立，测试得到的是单线程 CPU 绘制吞吐量。

## 本机连续帧记录

2026-12-17 在 Windows x64 工作流编译器的原生产物上，按上述方法在 640×360 下测量。同期还有受限的引擎测试运行。这组数据用于确定优先优化的位置，不能作为目标设备的性能承诺。

| 配置 | 帧数 | 平均毫秒 | P95 毫秒 | P99 毫秒 | 平均 FPS |
| --- | ---: | ---: | ---: | ---: | ---: |
| 基础 | 100 | 100.10 | 126 | 156 | 9.99 |
| 景深 | 100 | 170.88 | 204 | 229 | 5.85 |
| 后处理体积 | 100 | 673.79 | 818 | 865 | 1.48 |
| 景深与后处理体积 | 100 | 811.98 | 968 | 1167 | 1.23 |

本配置未达到实时帧预算。下一轮应在同一机器的空闲环境复测，分开计时全图摘要、各后处理通道和光栅化。优化时保留原始全分辨率帧与哈希用于检查画质回归。
