# 在 Inspector 预览 PMX 和 PMD

在工程的 `assets/` 下选中模型。Inspector 保留材质分段，接受两种漫反射贴图布局。

1. **编号文件优先**。若模型名为 `Sail.pmx`，源纹理槽 2 和 0 对应 `Sail.pmx.2.png` 与 `Sail.pmx.0.png`。任一使用中的编号文件存在时，必须用编号文件提供整组。
2. **原模型名称**。没有编号文件时，才匹配模型同目录的 `textures/`。模型标签须被 [MmdTextures.Relative](../../src/render/MmdTextures.wang) 接受。只读该目录直接包含的 PNG，按枚举得到的原始文件名精确匹配。拒绝路径链接、非普通文件、重复名称和大小写不符。枚举有 2048 条记录的限制。

缺图、解码失败或读入时发生变化会在面板显示诊断。已有的完整贴图组保留到下一批成功。首次无贴图时使用材质底色。两种来源不能拼成一批。在模型旁放置同名 VMD 可使用现有播放、暂停和步进功能。漫反射预览仍按不透明表面绘制，没有计算头发透明混合、Toon 或球面贴图。

## 预算

| 范围 | 上限 |
| --- | --- |
| Inspector MMD 文件 | 16 MiB，262144 个顶点、262144 个三角形 |
| 漫反射 PNG | 16 个使用中的槽，单张 16 MiB，合计 32 MiB |
| 图像尺寸 | RGB8 或 RGBA8 非交错，宽高各 4096，整组 83886080 像素 |
| 软件面板 | 512×512，最多 2000000 次包围盒像素检查 |

保留原始分辨率，满额 RGBA 数据为 320 MiB。解压、几何、深度和替换期间仍有效的旧图会额外占用内存。初次解码同步执行，大图组会有等待。刷新根据文件大小和修改时间复用已解码的图像。此预算只适用于编辑器的 MMD 预览。OBJ、GLB、场景实例和普通 `AttachMaps` 保留原有预算。

## 无窗口复验

从引擎仓库根目录运行，`WANG_HOME` 需使用与编辑器锁匹配的已有依赖缓存。下面的 `$project` 是授权的本地工程，`$model` 为其中的真实相对路径。探针不导出模型、贴图或截图。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
Invoke-BeProcess $w @('test','editor/tests/MmdMaps.test.wang','--strict') 60 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test','editor/tests/MmdMaps.test.wang','--strict','--native') 60 -SlotWaitSeconds 30
$lease=New-BeRunCache
try {
    $probe=Invoke-BeBuildBin -Wang $w -Root "$PWD/editor" -Entry "$PWD/editor/tests/MmdStudioProbe.wang" -OutDir "$($lease.FullName)/bin" -ExtraArgs @('--backend','native','--no-plugins') -RequireOwnership -TimeoutSeconds 160 -SlotWaitSeconds 30
    Invoke-BeProcess $probe.Exe.FullName @($project,$model) 160 -SlotWaitSeconds 30
} finally { Close-BeRunCache $lease }
```

macOS arm64 本次实测在临时工程副本选中 116537 顶点、167896 三角形、219 骨、49 材质的 PMX。10 张贴图合计 76685824 像素，读取 10 次，未修改的刷新没有重读。320×400 软件面板旋转至 32°、20° 后覆盖 11618 像素，哈希 `1060558948`。一次加载 7475 ms，首帧绘制 46 ms，刷新并转动重绘 42 ms。这些是单次 CPU 墙钟结果，未验真实桌面窗口、GPU、Windows 或 Linux。

另用 [MmdMapInspector](../tests/MmdMapInspector.wang) 在自建小样本验证编号优先、命名切换、损坏回滚、大小写拒绝、重复标签及 POSIX 路径链接拒绝。两种执行模式各通过 5 项贴图与姿态用例。
