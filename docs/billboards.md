# 2.5D 像素精灵与 3D 网格混合渲染

[Billboard](../src/render/Billboard.wang) 把图集中的一块像素图放在透视或正交相机前，与 [3D 软件管线](../src/render/Pipeline.wang) 共用同一张 `image.Image` 的 RGB 和深度缓冲。[示例场景](../src/tools/BillboardShot.wang) 用网格搭出石台，用锁定世界 Y 轴的精灵画树，用平行于画面的精灵画悬浮晶体。

## 接入一帧

以下片段适用于 `src/tools/` 下的 Wang 文件。准备好相机 `cam`、场景 `sc`、目标图 `dst`、图集 `atlas` 和透明度列表 `mask` 后，初始化一次视图、精灵和渲染统计对象。

```wang
import "../core/Image.wang" as image;
import "../render/Pipeline.wang" as pipeline;
import "../render/Billboard.wang" as bb;
```

```wang
const view = bb.view();
const stats = pipeline.render_stats_new();
const tree = bb.sprite(atlas, mask);
tree.position.x = 1.0;
tree.width = 1.5;
tree.height = 2.1;
tree.lock_y = true;

// 每帧只清屏一次。网格和精灵之间保留深度。
image.clear(dst, 23, 28, 58);
pipeline.render_scene(sc, cam, dst, stats);
Assert(bb.prepare(view, cam, dst));
const written = bb.draw(view, dst, tree);
Assert(written >= 0);
```

同一相机和分辨率下，多个精灵可复用一次 `prepare`。相机姿态、视场角、裁剪面或输出尺寸变化后要重新准备。准备失败返回 `false` 并使旧视图失效。`draw` 返回写入的像素数，完全被遮挡、裁掉或透明时返回 `0`，视图无效、图集越界或遮罩长度错误时返回 `-1`。

## 正交视图

横版 2D 和斜视 2.5D 可以保留三维场景，把上例中的投影准备改成以下调用。这里的 6.0 是整个画面在世界空间的高度。16∶9 时完整宽度约 10.67。同一个平面沿视线移动时屏幕尺寸不变，倾斜和遮挡仍然影响哪些像素可见。

```wang
Assert(pipeline.render_ortho(sc, cam, dst, stats, 6.0));
Assert(bb.prepare_ortho(view, cam, dst, 6.0));
Assert(bb.draw(view, dst, tree) >= 0);
```

接着可为[空间 UI](world-canvas.md) 调用 `world.begin_ortho(f,cam,6.0)`。网格以正向距离做线性插值，再求倒数写深度。精灵与 UI 在像素中心反求同一深度。正交视图忽略 `fov_deg`。带 `lock_y` 的精灵面向平行视线，俯视时若没有水平朝向则不绘制。

## 坐标与采样

| 参数 | 用法 |
|---|---|
| `position`、`width`、`height` | 锚点位置和正宽高都用世界单位。初始宽高为整张图集的像素尺寸除以 100。切换图块时按需要另设宽高。 |
| `pivot_x`、`pivot_y` | 从图块左上角起算，向右、向下分别从 0 增至 1。默认 `(0.5, 1.0)` 适合树根，对称悬浮物可改为 `(0.5, 0.5)`。 |
| `sx`、`sy`、`sw`、`sh` | 图集内左上角像素位置和像素宽高，默认整图。最近邻采样，`flip_x` 只左右镜像当前图块。 |
| `lock_y` | 默认关闭，平面平行于相机画面。开启后保持世界 Y 轴直立，绕 Y 轴朝向相机。相机在锚点正上或正下方时无水平朝向，跳过该精灵。 |
| `snap` | 默认开启，将投影锚点对齐到整数像素。透视仍会改变精灵大小，需要连续亚像素运动时可关闭。 |
| `mask`、`cutoff` | `mask` 为 `List<int64>`，空列表表示全不透明。否则按整张图集行优先存储每像素 0 到 255 的透明度，索引为 `y * atlas.w + x`。值低于阈值时保留原颜色和深度，其余按不透明写入。阈值范围 1 到 255，默认 128。 |

## 深度与限制

- 先画不透明网格，再画精灵。两者都使用相机前向距离的倒数，值越大越近，等深时保留先画的像素。`image.clear` 将深度重置为 `1.0`，渲染器为恰好一个单位远的表面保留相邻的浮点值以区分空像素。
- 精灵逐像素求平面交点并检查近、远裁剪面。网格在透视除法前裁掉越界部分，保留交点的纹理坐标、光照和深度。精灵跨过相机所在平面时，候选范围可能扩大到整个画面。
- 图集与目标图必须使用不同的像素缓冲。此路径支持软件透视投影和透明裁剪，未提供半透明混合、光照、投影阴影或 GPU 批处理。

## 双端测试与小场景出图

在仓库根目录用 Windows x64 的 `pwsh 7.7+` 运行。[测试文件](../tests/Billboard.test.wang) 中的 5 个基础用例覆盖图集裁剪与镜像、网格遮挡、距离 1 和 0.5 时的反向绘制顺序、相机裁剪与像素对齐、直立精灵部分穿过近裁剪面。另有 3 个回归用例检查网格完全越界、部分穿过近面或远面、同时跨过两面时的遮挡与插值。两套测试串行执行，出图只跑一次原生程序。示例的 640×360 RGB 帧指纹为 `frame_hash=-6324858937898588`。

```powershell
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/Billboard.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','tests/Billboard.test.wang','-j','1','--native') 300
$run = New-BeRunCache
try {
    $bin = Join-Path $run.FullName 'bin'
    Invoke-BeProcess $wang @('build-bin','src/tools/BillboardShot.wang','--backend','native','--no-plugins','-o',$bin) 300
    Push-Location -LiteralPath $run.FullName
    try {
        $log = Invoke-BeProcess "$bin/blackengine.exe" @() 60
        $log
        if ($log -cnotcontains 'billboard.png 640x360 frame_hash=-6324858937898588') {
            throw 'Unexpected billboard frame'
        }
    } finally { Pop-Location }
    $build = [IO.Directory]::CreateDirectory((Join-Path $PWD 'build'))
    if ($build.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked build directory' }
    [IO.File]::Move("$($run.FullName)/billboard.png","$($build.FullName)/billboard-dock.png",$true)
} finally { Close-BeRunCache $run }
```

命令只保留最新的 `build/billboard-dock.png`，临时可执行文件随本次受管目录一起释放。
