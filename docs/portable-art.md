# 导入 Unity 包和 Unreal Editor 导出素材

在 BlackEngine 仓根执行。先用 `inspect` 查看分类。想保留源文件或逐项审查时，使用 `stage` 生成新目录，再从该目录导入已核验的组。命令不会安装 Unity、UE 或运行包内代码。

```powershell
$file = Read-Host '本机 .unitypackage 的完整路径'
$game = Read-Host '已有 BlackEngine 工程目录'
pwsh -NoProfile -File ./tools/be.ps1 art inspect $file
pwsh -NoProfile -File ./tools/be.ps1 art stage $file character ./character-review
Get-Content ./character-review/report.json -Raw
pwsh -NoProfile -File ./tools/be.ps1 library import ./character-review art $game
```

`stage` 要求目标目录不存在，父目录存在且与工作区临时目录同卷。只有源文件时，只提供源文件和清单，跳过最后一行。检查原包、许可和转换结果后再决定是否在游戏中使用。素材来源和授权文件请自行随项目留存，导入工具不会代为接受许可。

## 从 Unreal Editor 导出

按 [Epic 的 glTF 导出说明](https://dev.epicgames.com/documentation/en-us/unreal-engine/how-the-gltf-exporter-handles-unreal-engine-content) 选择二进制 GLB，优先嵌入贴图和缓冲区。也可以单独导出 PNG 或 PCM16 WAV。直接导入会更新同名库的整个 art 组，每个独立文件请使用不同库名。以下示例用仓内原创 GLB 演示相同入口。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 art import ./assets/models/orbit.glb orbit_model $game
```

用 [Library.Load 和 Library.Path](asset-library.md) 读取库名 `orbit_model`、组 `art`、ID `main`。Unity 包内 ID 是 `u` 加小写 Unity GUID。保留原 GUID 的改名不会改变这个 ID。它与工程侧车 UUID 彼此独立。导入不会改写场景、添加角色或自动绑定材质。网格仍需按[静态模型流程](static-models.md)验证。

| 返回项 | 文件处理 |
|---|---|
| accepted | GLB 2.0、PNG（8 位 RGB/RGBA）、JPEG、PCM16 单声道或双声道 WAV 进入内容寻址资源库 |
| converted | accepted 中由 TGA 转换为 PNG 的数量。stage 在 sources 里额外保留原始 TGA |
| sources | FBX、OBJ 仅由 stage 保存到 sources，直接 import 不保存它们 |
| skipped | 包内 .cs、.dll、.shader、.prefab、.mat 和其他非白名单资产只在清单中列出 |

`inspect` 在 64 项以内返回 files。更大的包查看 `stage` 的 report.json。它记录原始路径、稳定 ID、分类、输出路径和已保存文件的 SHA-256。Unity 路径只用于显示和查询，文件名来自生成的 ID 和已知类型。源文件里的相对依赖没有重写。对单文件输入，未知格式会报错。`.uasset`、`.umap` 需先在 Unreal Editor 中导出。没有蓝图、Unity 场景或 Shader 翻译器。Demo3D 的骨骼读取范围见[角色复验](../examples/ChronoArena/Character.md)。

## TGA 贴图

支持无调色板的 8 位灰度、24 位 BGR 与 32 位 BGRA，包括原始数据和 RLE。按原点标志恢复为左上起始的 RGBA8，保留原始颜色数值与存储的透明通道，再编码为 PNG。没有自动设置色彩空间、法线方向或材质槽。每张上限 16777216 像素，一批转换的 PNG 总计最多 256 MiB。报告的 `image/tga` 项包括原始 TGA 路径、PNG 路径、尺寸、PNG 文件及 RGBA 像素摘要。

## 边界与复验

输入为 1 字节至 128 MiB 的本地普通文件。Unity 包要求单成员 gzip 和受支持的 tar 布局，解压上限 256 MiB、65536 个 GUID。校验 CRC、tar 头、成员边界、Assets 路径与重复项，拒绝链接、穿越、坏包和格式校验失败的已知资产。检查容器结构不能保证完整解码或渲染。损坏输入不会替换已发布的项目索引。

下例使用受管临时目录。另测大包时在生成 orbit 样包的同一位置加上 `Invoke-BeProcess $exe @('--large') 150`，然后在清理前执行 `& ./tools/be.ps1 art stage "$dir/large.unitypackage" large "$dir/large"`。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$lease = New-BeRunCache
try {
    $dir = $lease.FullName
    $fixture = (Get-Item ./packages/asset-library/tests/ArtFixture.wang).FullName
    $exe = (Invoke-BeBuildBin -Wang $w -Entry $fixture -OutDir "$dir/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 145).Exe.FullName
    Copy-Item ./assets/models/orbit.glb "$dir/orbit.glb"
    New-Item "$dir/project/assets" -ItemType Directory -Force | Out-Null
    Set-Content "$dir/project/blackengine.project.json" '{"format":"blackengine.project/1"}' -Encoding utf8NoBOM
    Push-Location $dir
    try { Invoke-BeProcess $exe @('orbit.glb') 90 } finally { Pop-Location }
    & ./tools/be.ps1 art inspect "$dir/sample.unitypackage"
    & ./tools/be.ps1 art stage "$dir/sample.unitypackage" demoart "$dir/review"
    & ./tools/be.ps1 art import "$dir/sample.unitypackage" demoart "$dir/project"
    & ./tools/be.ps1 art import "$dir/sample.unitypackage" demoart "$dir/project"
    $index = "$dir/project/assets/libraries/demoart/art.tsv"
    $before = (Get-FileHash $index).Hash
    try {
        & ./tools/be.ps1 art import "$dir/bad.unitypackage" demoart "$dir/project"
        throw 'Invalid archive accepted'
    } catch {
        if (!$_.Exception.Message.Contains('unsafe pathname')) { throw }
    }
    if ($before -cne (Get-FileHash $index).Hash) { throw 'Index changed' }
    Push-Location $dir
    try {
        Invoke-BeProcess $exe @('--verify') 60
        Invoke-BeProcess $w @('run',$fixture,'--','--verify') 70
    } finally { Pop-Location }
} finally { Close-BeRunCache $lease }
```

macOS M4 本地实测，合成包中 1 个 GLB 入库，1 个 FBX 留作源，2 个代码占位文件跳过。第二次导入 copied=0、reused=1。坏路径位于最后一个成员，索引保持不变。VM 与 native 读回 275504 字节逐字节一致。另将原场景副本指向该 GLB，场景检查识别 8 个模型节点，`be asset gltf` 报告 8 个网格、7873 个顶点、13584 个三角形。额外的 113263063 字节 stored-block 样包能跳过大占位并保留尾部 FBX。此样包只验证容量。

## 真实包复验

在 macOS M4 上使用本机提供的 UnityChan_v1.4.0.unitypackage（104376931 字节）和 release Wang（SHA-256 前缀 `943d82d77441`）。原生 stage 用时 25.46 秒，含编译缓存检查、复制、解压、转换、写入和校验。531 个文件中，391 段 WAV、7 张 PNG、2 张 JPEG 和 14 张由 TGA 转换的 PNG 可入库。28 个 FBX 仅保留源文件。另有 89 项跳过，包括 13 个 C# 文件。原包和输出留在本机。使用者需按原包内的许可处理署名及分发。

对已用 `be art stage FILE unitychan ./build/UnityChan-Art` 暂存的包，可在临时工程复验读回。命令不需要将用户素材放入提交。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$art = (Get-Item ./build/UnityChan-Art).FullName
$lease = New-BeRunCache
try {
    $dir = $lease.FullName
    $exe = (Invoke-BeBuildBin -Wang $w -Entry 'packages/asset-library/tests/ArtReadback.wang' -OutDir "$dir/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 145).Exe.FullName
    New-Item "$dir/project/assets" -ItemType Directory -Force | Out-Null
    Set-Content "$dir/project/blackengine.project.json" '{"format":"blackengine.project/1"}' -Encoding utf8NoBOM
    Copy-Item "$art/report.json" "$dir/project/report.json"
    & ./tools/be.ps1 library import $art art "$dir/project"
    Push-Location "$dir/project"
    try { Invoke-BeProcess $exe @('unitychan','report.json') 140 } finally { Pop-Location }
} finally { Close-BeRunCache $lease }
```

实测 414 个索引项、414 个对象、152510632 字节，文件摘要均匹配。14 个转换结果解码后的 RGBA 摘要与编码前相同。模型和动画另由 [Demo3D 原生角色](../examples/ChronoArena/Character.md) 直接消费暂存的 FBX 7400，完成 HD 与 4K 读回。尚未验证 UE 编辑器实际导出、Windows 和 Linux。
