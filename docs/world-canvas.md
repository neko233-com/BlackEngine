# 把 2D UI 放进 3D 场景

[WorldCanvas.wang](../src/ui/WorldCanvas.wang) 将现有 [CanvasSystem](../src/ui/CanvasSystem.wang) 绘制到可复用纹理，再把纹理投影到世界平面。适用于控制台、设备屏幕、角色头顶血条和可点击的空间面板。原有 `CanvasSetOrigin` 仍控制画布内部的二维偏移。空间位置、尺寸与朝向由 `Surface` 设置。

## 接入场景

可选的[硬件画布](gpu-ui.md)先用 `canvas_gl.Refresh(d,s)` 提交纹理并同步命中表，成功后用 `world.DrawPublished(f,s)` 投影。动态粒子由调用方主动刷新。若表面尚未发布或布局已失效，该投影调用返回 −1。投影、遮挡与指针坐标仍使用下述空间规则。

以下片段可放在 `src/tools/` 的 Wang 程序中。引入 `../ui/WorldCanvas.wang` 为 `world`，`../ui/CanvasSystem.wang` 为 `ui`，`../ui/Canvas.wang` 为 `canvas`，`../core/Bmath.wang` 为 `m`。宿主已有场景目标图 `img`、透视相机 `cam` 和屏幕指针 `pointer`。

```wang
// 初始化一次。17 为游戏分配的稳定表面 ID。
const f=world.Frame(img);
const s=world.Surface(17,320,160);
s.center=m.V3(0.0,1.4,0.0);
s.right=m.V3(1.0,0.0,-0.3);
s.width=2.4;
s.height=1.2;
s.radius=14;
const action=ui.CanvasAddElement(s.sys,0,-1,canvas.RtFill(),"button",0x275c77,"",true);

// 每帧先清屏并在同一 img 中画完所有不透明 3D 网格。
if (!world.Begin(f,cam)) { Panic(f.error); }
if (world.Draw(f,s)<0) { Panic(f.error); }

// 全部世界画布绘制完成后，用当前帧的指针边沿事件驱动交互。
const hit=world.Route(f,pointer);
if (hit.surface==17 && hit.target_id==action && hit.kind=="click") {
    Io.Println("connected");
}
```

1. `Frame(img)` 绑定固定尺寸的 CPU 图像，宽高各 1 至 4096。改变渲染分辨率时调用 `world.Retarget(f,img)`，成功后重新准备相机。旧命中和按下状态会失效。所有权数组按使用过的最大目标复用。若需要释放峰值容量，可在切换场景时更换 Frame。每个目标像素额外保存一个 int64 命中记录。多个空间面板共用这一份记录。
2. `Surface(id,w,h)` 需要非负唯一 ID，纹理宽高各 1 至 2048。每个表面有一个 `sys` 和一张 `texture`。默认宽高按每 100 个纹理像素对应 1 个世界单位换算。画布局部坐标从左上角开始，向右、向下递增。世界单位宽高与纹理比例不同时内容会拉伸。
3. `Begin(f,cam)` 复用 [billboard.Prepare](../src/render/Billboard.wang) 快照相机参数，并使上一帧的像素记录失效。它不会清除颜色和深度。先清屏、画网格及其他遮挡物，再画世界 UI。所有面板绘制完毕后才能取命中。后续再向同一目标写入网格或对画面做几何扭曲，命中记录不会随之更新。
4. 每帧可提交最多 256 块表面，每块只调用一次 `Draw`。返回值为本次实际写入的像素数，完全被遮挡或在视野外时为 0，参数错误返回 −1 并设置 `f.error`。后续更近的表面可覆盖先前的像素。
5. 静态纹理可跨帧复用。首次绘制以及布局失效后自动重绘。直接修改文字、颜色、背景或交互过滤选项后设置 `s.dirty=true`。直接修改锚点、层级等布局数据时还要设置 `s.sys.layout_dirty=true`。自绘图表可先调用 `world.Refresh(s)`，随后向 `s.texture` 写入像素。每次刷新都会重新清底并绘制控件，自绘装饰需要随之重画。

## 2D 视图与屏幕对齐

正交相机调用 `world.BeginOrtho(f,cam,verticalSize)`。参数是画面完整高度的世界单位数。它必须与[网格和精灵](billboards.md#正交视图)相同。前方物体仍能遮挡位于后方的 UI。切回透视时只需恢复 `world.Begin` 和对应网格、精灵调用。两种投影都不改变控件树与纹理。

把面板固定到屏幕矩形时，在每帧准备好相机之后、提交画布之前调用以下方法。示例把它放在距离相机 2 个世界单位的平面上，距离左上角各 24 个渲染像素，宽 240 高 120。平面仍参与场景深度测试。

```wang
Assert(world.Pin(f,s,24,24,240,120,2.0));
Assert(world.Draw(f,s)>=0);
```

`pin` 根据相机轴、投影和分辨率写入表面位置、世界宽高与 `billboard=true`。允许一部分位于画面外。超过近远平面或宽高无效时返回 false 并保留原姿态。回到世界固定位置前恢复原来的位置、尺寸与 billboard 设置。尺寸或镜头改变时重新 pin。工程内的 `.canvas` 可用 [解码器和检查器](canvas-assets.md) 直接复用。

## 投影、遮挡与命中

默认面向世界 +Z。右轴由 `right` 给出，`up` 经正交化得到上轴，两轴不能平行。默认单面显示，`twoSided=true` 允许从背面看到镜像。设置 `billboard=true` 后使用相机的水平和垂直轴。按目标像素中心反求平面纹理坐标，逐像素裁剪近远平面，使用与光栅器一致的倒数深度。相同深度保留先写者。

`radius` 是纹理像素圆角半径，范围为 0 至短边的一半。`background` 是 RGB24 底色。`colorKey` 默认 −1，设置为 RGB24 值可使该颜色完全透空。例如把背景和色键都设置为 `0xff00ff`，保留散落的标签和按钮。透明区域保持原有颜色、深度和命中。采用最近邻采样。

半透明表面需在不透明几何之后从远到近提交。相交的透明平面应拆分排序，单次提交无法对交叉片段重新排序。透明度采用 RGB8 整数混合。

| 字段 | 作用 |
| --- | --- |
| `opacity` | 0 至 255 的整面不透明度，默认 255 |
| `alpha` | 空列表表示全覆盖，或按纹理逐行存放每像素覆盖率。各值限制在 0 至 255，与整面不透明度相乘后四舍五入 |
| `hitAlpha` | 命中的最小有效覆盖率，默认 1。设为 256 时装饰层不拦截已经绘出的控件 |

覆盖率为零时不改颜色、深度或命中。非零时混合并写深度，低于命中阈值时保留此前的命中。圆角和色键在混合前执行。

`Pick(f,x,y)` 返回被看见的表面、局部像素 `x,y` 和最上方可交互控件的 `target_id`。命中背景时表面 ID 仍有效，控件 ID 为 −1。没有命中时两种 ID 和坐标都是 −1。默认只接收 `button`，避免文字遮住按钮。设置 `buttonsOnly=false` 后可命中所有可见控件。局部路由复用 [event.Dispatch](../src/ui/Event.wang)，遵守层级裁剪和绘制顺序。

`Route(f,pointer)` 接收渲染目标坐标，通过 `kind` 返回 `hover`、`press`、`drag`、`click` 或 `none`。只有同一表面同一控件内的按下与释放才能触发点击。此便捷入口跟踪一个指针。悬停样本和矛盾的双边沿都会清除该入口的旧按压，`Pick` 只查询命中。失焦或控件销毁时调用 `Cancel(f)` 清理按下状态。多个触点、窗口缩放和黑边请使用[多指针路由](world-input.md)。在一次绘制及其输入处理完成后再改动表面 ID、纹理尺寸或布局。

## 无窗口验证

在仓库根目录用 PowerShell 7.7+ 执行。[测试](../tests/WorldCanvas.test.wang) 覆盖前景网格、面板重叠、色键和圆角、跨帧点击、倾斜平面、双面显示、裁剪和缓冲复用。[样帧程序](../src/tools/WorldCanvasShot.wang) 只接收一个 PNG 输出路径，建议指定新文件。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/WorldCanvas.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','tests/WorldCanvas.test.wang','--strict','--native') 120
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @(
        'build-bin','src/tools/WorldCanvasShot.wang','--backend','native','--no-plugins','-o',$bin
    ) 240
    $exe = @(Get-ChildItem -LiteralPath $bin -File -Filter '*.exe')
    if ($exe.Count -ne 1) { throw 'Expected one native executable' }
    New-Item -ItemType Directory -Path build -Force | Out-Null
    $out = Join-Path $PWD 'build/world-canvas.png'
    if (Test-Path -LiteralPath $out) { throw 'Choose a new PNG path' }
    Invoke-BeProcess $exe[0].FullName @($out) 90
} finally {
    Close-BeRunCache $run
}
```

本机样帧为 800×450，控制台写入 71564 像素，飞行器标签写入 5259 像素。前景立柱遮住的目标像素 (151,310) 不可交互，点击 (255,300) 命中表面 17 的按钮 0，对应局部像素 (97,177)。样帧摘要为 `frame_hash=4294317172277447`。
