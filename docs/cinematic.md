# 电影 Timeline 与镜头工作坊

## 导入和学习

用以下命令查看、按需导入和检查原创课程。导入会在现有工程的 `assets/cinematics/` 下新建课程目录。主场景和项目入口照常使用原来的配置。课程只包含可编辑的场景、时间轴和说明。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cinematic list
pwsh -NoProfile -File ./tools/be.ps1 cinematic import checkpoint-dialogue ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 cinematic inspect ./MyGame/assets/cinematics/checkpoint-dialogue/main.cinematic.json 5300 zh-CN
pwsh -NoProfile -File ./tools/be.ps1 cinematic render ./MyGame/assets/cinematics/checkpoint-dialogue/main.cinematic.json ./checkpoint.png 5300 zh-CN
```

| 课程 | 观察点 |
| --- | --- |
| [中庭揭示](../examples/cinematic-lessons/atrium-reveal/README.md) | 建立空间、遮挡、横移揭示、强调细节 |
| [关卡对话](../examples/cinematic-lessons/checkpoint-dialogue/README.md) | 双人景、正反打、180° 轴线与视线留白 |
| [信号追逐](../examples/cinematic-lessons/signal-pursuit/README.md) | 跟拍、主观视角、镜头切换与运动连续性 |

在 Editor 的 Project 中选中导入的 `main.cinematic.json`，从 **Assets → 镜头时间轴** 打开停播预览。可以播放、暂停和拖动时间轴，或用 **Ctrl+← / →** 跳到前一镜或后一镜。镜头参数和字幕随播放头更新。渲染命令输出 1920×1080 PNG 和该帧的镜头、焦距、对焦、光圈与字幕文本。PNG 保留转场，字幕通过元数据交付。

## 镜头数据

`be.cinematic/1` 使用毫秒。每段有稳定 ID、起止时间、混合时长和按段内时间排列的相机键。相邻段首尾相接为硬切；重叠长度等于入镜段的混合时长时，按绝对时间计算混合。首段从 0 开始，末段覆盖全片。可选 `roll` 以度为单位，范围 −180 至 180，0 保持水平。垂直俯拍使用场景 Z 轴确定画面方向。字幕与淡入淡出是独立轨道。相机轨道只读取同目录中声明的 `.film-scene.json` 场景。参考 [Unity Cinemachine 的切镜与重叠混合](https://docs.unity.cn/Packages/com.unity.cinemachine%403.1/manual/concept-timeline.html) 和 [UE5 Sequencer 的 Camera Cuts](https://dev.epicgames.com/documentation/unreal-engine/creating-camera-cuts-using-sequencer-in-unreal-engine)。

## 实时剧情演出

相同时间轴可以加一个同名 `.director.json`。例如 `main.cinematic.json` 配 `main.director.json`。导演数据指定每个剧情段在时间轴上的区间、剧情提示和分支。游戏在固定 tick 传入信号与整数状态。段结束时按声明顺序选择满足条件的分支，等待段会保持当前位置直到条件满足。一次进入只发出一次对应的剧情提示，重复采样画面不会再次触发。

在信号追逐课程中，`intercept` 需要同时收到拦截信号和 `target_visible=1`。`observe` 会切到观察路线。两条路径复用同一条镜头时间轴。以下命令分别检查等待、拦截和观察，并输出实际访问的剧情段、该帧的相机与发出的提示。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cinematic story ./MyGame/assets/cinematics/signal-pursuit/main.cinematic.json
pwsh -NoProfile -File ./tools/be.ps1 cinematic story ./MyGame/assets/cinematics/signal-pursuit/main.cinematic.json intercept 420 target_visible=1 actor_x_mm=800
pwsh -NoProfile -File ./tools/be.ps1 cinematic story ./MyGame/assets/cinematics/signal-pursuit/main.cinematic.json observe 420
```

命令行试演只读取时间轴和导演数据，可以在场景与美术资产完成前验证剧情。`actor_x_mm`、`actor_y_mm`、`actor_z_mm` 和 `actor_yaw_deg` 用于模拟实时角色的位置和朝向。输出同时包含原始镜头位置和绑定后的镜头位置。

在 Editor 的镜头时间轴切换到 **剧情**，点击播放即可在停播状态下跑到选择点。点击分支按钮会提交该分支的信号与状态条件，供本地试演。点击 **重新开始** 清空试演状态，再走另一条路线。可切回 **时间轴** 拖动播放头检查任意镜头。

修改时间轴、导演数据、电影场景或项目的 `assets/post.json` 后，在面板中点击 **刷新资源**。兼容候选会一起生效，保留剧情位置和已经送出的提示。出现错误时可以继续使用当前预览，在状态栏查看原因。游戏运行时也可应用同一组资源。 [演出资源热更](hot-reload.md#演出资源与项目扩展)

游戏使用 `CinematicPlayback` 一次加载导演与镜头数据。固定 tick 调用 `Step(dtMs,facts)`，游戏事件调用 `Post(signal)`。例如 60 Hz 可用 `tick * 1000 / 60` 的相邻整数差得到毫秒步长。打开演出后和每次 `Step` 后读取当前 `session.cues`，由游戏触发对白、灯光、角色或控制逻辑。渲染时调用 `SampleCamera(language)`，或者将场景中实际演员的位置和朝向交给 `SampleBoundCamera`。镜头的焦距、对焦、光圈、字幕和淡入淡出随采样输出。[Wang 接口](../src/game/CinematicPlayback.wang)

导演数据和场景数据都是可验证的惯用 JSON。剧情提示是数据，具体动作由项目显式订阅。[UE5 Sequencer Event Track](https://dev.epicgames.com/documentation/en-us/unreal-engine/cinematic-event-track-in-unreal-engine) · [UE5 运行时绑定](https://dev.epicgames.com/documentation/unreal-engine/dynamic-binding-in-sequencer)

## 转译自有镜头

把有权使用的相机位置、注视目标和镜头数据整理成 `*.camera-table.json`。它使用上面的时间轴字段，`format` 写 `be.camera-table/1`，再增加 `source`，取 `unity` 或 `unreal`。转换器校验镜头表并生成 `be.cinematic/1`。Unity 表用米和 Y 向上，转换时反转 Z。Unreal 表用厘米和 Z 向上，位置按 `(Y, Z, -X) / 100` 转换，焦距仍用毫米。素材须另行准备同名的 BlackEngine 场景。参考 [Unity 与 Unreal 的坐标和单位说明](https://dev.epicgames.com/documentation/unreal-engine/unity-to-unreal-engine-frequently-asked-questions-faq)。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cinematic convert ./my-shot.camera-table.json ./my-shot.cinematic.json
```

当前转换范围是相机采样、剪辑区间、字幕和淡入淡出。Unity Timeline、UE Level Sequence、角色绑定、蓝图和材质需要单独转译。官方课程使用原创数据。

## CPU 镜头轨 API

[Cinematic.wang](../src/render/Cinematic.wang) 以绝对毫秒采样镜头。[CinematicRenderer.wang](../src/render/CinematicRenderer.wang) 使用 [CPU 管线](../src/render/Pipeline.wang) 渲染 `scene.Scene`。暂停、倒放或跳转无需补跑中间帧。场景中角色与灯光的动画需要由调用者同步采样。

## 使用

在 `src/tools/` 下引入 `../render/Cinematic.wang`、`../render/CinematicRenderer.wang` 和 `../core/Bmath.wang`，分别命名为 `film`、`render` 和 `m`。以下代码使用已有场景 `sc` 与时间轴状态 `state`。

```wang
const r=render.Create(320,180);
r.aspect=2.39;
const target=m.V3(0.0,1.0,0.0);
const first=film.Key(0,m.V3(-1.0,1.2,6.0),target);
first.focus=2.5;
first.aperture=1.8;
Assert(render.Add(r,first));
const push=film.Key(1800,m.V3(0.5,1.6,4.0),target);
push.focal=42.0;
push.aperture=2.0;
push.ev=0.3;
Assert(render.Add(r,push));
const reverse=film.Key(2000,m.V3(1.0,1.5,-4.0),target);
reverse.cut=true;
Assert(render.Add(r,reverse));
if (!render.RenderTimeline(r,sc,state)) { Panic(r.error); }
```

只在初始化时创建 `Rig`、添加关键帧。每次刷新可调用 `render.RenderTimeline` 或 `render.Render(r,sc,ms)`，成功后读取 `r.output`。时间轴接口只读取 [TimelineState](../packages/BlackEngine-Timeline/src/Timeline.wang) 的 `time_ms`，由宿主调用 `TimelineAdvance` 控制速度、方向和循环。只需相机时可调用 `film.SampleKeys(keys,ms)` 直接采样镜头数据，无需为每次采样分配图像。若宿主自行渲染，可先定位，再把同一相机下的 RGB8 和深度写入 `r.raw`，最后调用 `render.Develop(r)`。返回 `false` 时读取 `r.error`。

- 关键帧在 0 至 86,400,000 毫秒内严格递增，最多 4096 个。`Add` 复制位置、目标与镜头参数。改动原对象不影响已添加的镜头。时间早于首帧或晚于尾帧时保持端点，负时间被拒绝。
- 相机默认向上为世界 Y。镜头时间轴的垂直视角使用备用向上轴。`Add` 保留原有的非垂直关键帧约束。默认使用按时间加权的三次 Hermite 曲线，镜头参数平滑缓入缓出。起点键设置 `smooth=false` 可使该段线性插值。目标键设置 `cut=true` 后，前一帧保持到切点，切点处直接切换。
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
