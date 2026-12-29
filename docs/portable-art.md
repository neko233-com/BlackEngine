# 导入 Unreal、Unity 和 Godot 美术资源

从仓库或 Full 发行包根目录运行以下命令。离线导入无需安装 Unity、Unreal Editor 或 Godot。仅解析本地数据，不运行项目脚本。使用 `stage` 暂存到新目录，审阅后再导入。

## 挑选资源并生成 Demo

```powershell
$src = './Island/Island.uproject'
$game = './MyGame'
$page = ./tools/be.ps1 art list $src --filter .umap --skip 0 --take 32 | ConvertFrom-Json
$page.files | Format-Table id,path,bytes
$id = $page.files[0].id
./tools/be.ps1 art inspect $src --select $id
./tools/be.ps1 art import $src island $game --select $id --select Props/Chair.uasset
./tools/be.ps1 art scene $game island $id assets/Island.scene
./tools/be.ps1 art import ./Characters characters $game --select Body.uasset --select Idle.uasset
```

`list` 只列清单，可按路径子串过滤，默认返回 64 项。按返回的完整路径或 ID 选择，大小写必须匹配。选择模式合并到原库，已有的其他条目继续有效。Unity 包需要先解开压缩流并校验所有成员，只有选择的资源和支持的依赖才会转换入库。重复内容共用对象。查看 `files[].dependencies`、`unresolved` 和 `requiresExport`，检查缺失的资源。仅有源文件的 FBX、OBJ 需要单独转换。

用 `be art animate PROJECT NAME SKIN_ID CLIP_ID assets/Idle.glb` 按骨名绑定已入库的 Unreal 骨骼网格与动画。命令返回匹配轨道数和未匹配的骨名。用 `be asset gltf PROJECT assets/Idle.glb --skinned` 读取蒙皮及采样动画。场景和动画输出路径必须是工程 assets 根目录中的新文件。生成场景时保留父子层级，把源坐标转换为 BE 坐标，并为缺失模型列出警告；不覆盖启动场景。

Wang 代码通过资源库读取已经校验摘要的对象。动画时间参数是 0 到 1 的归一化进度，返回源坐标系的局部位置、四元数和缩放。

```wang
import lib;
@Version("1")
fn Sample(clipId:string){
    const group=lib.Create();
    Assert(lib.Load(group,".","characters","art"));
    const clip=lib.Art(group,clipId);
    const track=Json.Get(Json.Get(clip,"tracks"),"[0]");
    const pose=lib.Pose();
    Assert(pose.Sample(track,0.5));
}
```

## Unity 和 Godot

Unity 支持 [文本序列化](https://docs.unity3d.com/ru/current/Manual/FormatDescription.html) 的 `.prefab`、`.unity` 和 `.mat`。从 GameObject 与 Transform 还原父子关系、名称和局部变换，按 `.meta` 或包内 GUID 解析网格、材质与嵌套 Prefab。Godot 支持 [TSCN 文本格式](https://docs.godotengine.org/en/latest/engine_details/file_formats/tscn.html) 的 `.tscn` 与 `.tres`，解析节点、外部资源、子资源、嵌套场景和常用变换。生成 BE 场景时支持基础几何、GLB 和常见纯色材质。二进制场景、脚本行为、Prefab 覆盖规则、复杂着色器和完整 UI 布局不做等价还原。

```powershell
$file = Read-Host '本机 .unitypackage 的完整路径'
$game = Read-Host '已有 BlackEngine 工程目录'
pwsh -NoProfile -File ./tools/be.ps1 art inspect $file
pwsh -NoProfile -File ./tools/be.ps1 art stage $file character ./character-review
Get-Content ./character-review/report.json -Raw
pwsh -NoProfile -File ./tools/be.ps1 library import ./character-review art $game
```

`stage` 要求目标目录不存在，父目录存在且与工作区临时目录同卷。只有源文件时，只提供源文件和清单，跳过最后一行。检查原包、许可和转换结果后再决定是否在游戏中使用。素材来源和授权文件请自行随项目留存，导入工具不会代为接受许可。

## 批量导入项目素材

直接传 UE 的 `.uproject` 将扫描同级 `Content/`。传 Godot 的 `project.godot` 将扫描所在目录。Unity 可以传 `Assets/` 或单独传入 `.unitypackage`。也可以指定一个较小的素材目录。全程不启动源项目，不执行其中的脚本和插件。目录扫描会跳过隐藏目录、构建缓存和非白名单文件。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 art inspect ./Island/Island.uproject
pwsh -NoProfile -File ./tools/be.ps1 art import ./Island/Content/Textures island_textures ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 art import ./Island/Content/Props/T_Stone.uasset stone ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 art import ./Garden/project.godot garden ./MyGame
```

不带 `--select` 的导入会更新同名库的整个 `art` 组。目录内的 ID 优先使用 Unity GUID，其他文件按相对路径生成。独立美术文件的 ID 通常为 `main`，按返回的 `files[].id` 使用。通过 `files[].file` 或 `Library.Path` 获取实际路径。导入保留原有场景、资产图和侧车。用 `be asset ensure PROJECT` 补齐新增对象的 GUID。

目录和原生包每文件上限 128 MiB，一次最多 65536 个候选、8 GiB。按扩展名、文件摘要和工具版本复用本机 `build/art-cache`。同一内容仅处理一次，重复导入仍校验原文件和已存对象。`processed`、`cached` 分别是新处理和复用的不同输入数。`library.copied` 是本次复制的对象数，`library.changed` 表示索引是否改变。检查和暂存也会填充本机缓存。

## Unreal 原生包

| 输入 | 当前处理 |
|---|---|
| UE4、UE5 带版本信息的编辑器包 | 检查包头、名称表、类引用和顶层导出。报告 `class`、`object`、`ue4`、`ue5`，后两项是序列化版本号 |
| Texture2D | 提取单层、单 mip 的 G8 或 BGRA8 源像素，生成 RGBA8 PNG。也接受尺寸一致、通过校验的内嵌 RGB8 或 RGBA8 PNG。跳过编辑器缩略图 |
| SoundWave | 支持 UE5 可直接读取的内嵌 PCM16 WAV |
| StaticMesh | 支持 UE4 RawMesh 和稠密三角形 MeshDescription 的源数据，生成包含位置及可用法线、UV 的 GLB |
| Skeleton、SkeletalMesh | 提取参考骨架。支持部分 UE4 单分段可编辑 LOD、16 位索引和每顶点至多四个权重，生成带逆绑定矩阵的蒙皮 GLB |
| AnimSequence | 读取原始轨道或可解析的 AnimDataModel，保留骨名、时长及局部变换采样 |
| Material、MaterialInstanceConstant | 提取标量、颜色、纹理引用、父材质和可读表达式连接，供代码检查和复用。不编译 UE 着色器 |
| World | 从关卡中的静态网格、骨骼网格等组件提取归属、引用和局部变换，保留厘米单位直至生成 BE 场景 |

原生读取覆盖部分 UE4 文件末尾原始或分块 zlib 数据，以及 UE5 文件内可识别的未压缩 FCompressedBuffer。兼容性由序列化布局决定。外置、虚拟化、Oodle 压缩、已烘焙游戏包、蓝图逻辑、Godot PCK 和原生着色器不在转换范围内。

出现 `requiresExport` 时，直接导入会停止，保留已有索引。用以下命令审阅可用部分。损坏的表、非法偏移或校验失败会报错。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 art stage ./Island/Content island ./island-review
Get-Content ./island-review/report.json -Raw | ConvertFrom-Json | Where-Object kind -eq requires_export
pwsh -NoProfile -File ./tools/be.ps1 library import ./island-review art ./MyGame
```

包表布局参考 [FPackageFileSummary](https://github.com/FabianFG/CUE4Parse/blob/master/CUE4Parse/UE4/Objects/UObject/FPackageFileSummary.cs) 和 [ObjectResource](https://github.com/FabianFG/CUE4Parse/blob/master/CUE4Parse/UE4/Objects/UObject/ObjectResource.cs)。图像源格式和外层压缩须分别判断。[Epic FTextureSource](https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/Engine/FTextureSource/GetSourceCompression)

## 可选的 Unreal Editor 联机导出

已在本机可信的 Unreal Editor 项目里启用 Remote Control API 和 glTF Exporter，并启动本机 HTTP 服务时，可按已加载的对象完整路径拉取。只连接 `127.0.0.1`，端口默认 30010。先用描述接口核对对象名和类型，再请求导出到临时 GLB，校验通过才更新库。保持服务仅供本机使用。接口依据 [Epic Remote Control HTTP](https://dev.epicgames.com/documentation/unreal-engine/remote-control-api-http-reference-for-unreal-engine) 和 [ExportToGLTF](https://dev.epicgames.com/documentation/unreal-engine/API/Plugins/GLTFExporter/Exporters/UGLTFExporter/ExportToGLTF/2?application_version=5.5)。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 art pull /Game/Props/SM_Chair.SM_Chair chair ./MyGame 30010
pwsh -NoProfile -File ./tools/be.ps1 art pull /Game/Maps/Island.Island level_art ./MyGame
```

按 [Epic 的 glTF 导出说明](https://dev.epicgames.com/documentation/en-us/unreal-engine/how-the-gltf-exporter-handles-unreal-engine-content) 选择二进制 GLB，优先嵌入贴图和缓冲区。也可以单独导出 PNG 或 PCM16 WAV。直接导入会更新同名库的整个 art 组，每个独立文件请使用不同库名。以下示例用仓内原创 GLB 演示相同入口。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 art import ./assets/models/orbit.glb orbit_model $game
```

用 [Library.Load 和 Library.Path](asset-library.md) 读取库名 `orbit_model`、组 `art`、ID `main`。Unity 包内 ID 是 `u` 加小写 Unity GUID。保留原 GUID 的改名不会改变这个 ID。它与工程侧车 UUID 彼此独立。导入不会改写场景、添加角色或自动绑定材质。网格仍需按[静态模型流程](static-models.md)验证。

| 返回项 | 文件处理 |
|---|---|
| accepted | GLB 2.0、PNG（8 位 RGB/RGBA）、JPEG、PCM16 单声道或双声道 WAV 进入内容寻址资源库 |
| converted | accepted 中由 TGA 转换或由 UE 原生包提取的数量。stage 在 sources 里额外保留原始 TGA |
| requiresExport | 目录和原生包中需要另行导出的数量。查看对应条目的 reason |
| sources | FBX、OBJ 仅由 stage 保存到 sources，直接 import 不保存它们 |
| skipped | 跳过的脚本及非白名单文件数。Unity 包清单中列出跳过的成员，目录扫描只计数 |

`inspect` 在 64 项以内返回 files。更大的包查看 `stage` 的 report.json。它记录原始路径、稳定 ID、分类、输出路径和已保存文件的 SHA-256。Unity 路径只用于显示和查询，文件名来自生成的 ID 和已知类型。源文件里的相对依赖没有重写。对单文件输入，未知格式会报错。Demo3D 的骨骼读取范围见[角色复验](../examples/ChronoArena/Character.md)。

## TGA 贴图

支持无调色板的 8 位灰度、24 位 BGR 与 32 位 BGRA，包括原始数据和 RLE。按原点标志恢复为左上起始的 RGBA8，保留原始颜色数值与存储的透明通道，再编码为 PNG。没有自动设置色彩空间、法线方向或材质槽。每张上限 16777216 像素，一批转换的 PNG 总计最多 256 MiB。报告的 `image/tga` 项包括原始 TGA 路径、PNG 路径、尺寸、PNG 文件及 RGBA 像素摘要。

## 边界与复验

执行 `pwsh -NoProfile -File ./tools/test-art-scenes.ps1` 验证 Unity 包选择、场景层级和 Godot 嵌套实例。执行 `pwsh -NoProfile -File ./tools/test-unreal-art.ps1` 验证批量入库、增量处理、拒绝坏包、模拟本机 UE 接口和 GLB 读回。执行 `pwsh -NoProfile -File ./tools/test-asset-library.ps1` 复验 Wang 解释器及原生后端。测试使用合成包和仓库已有的模型，未包含第三方素材。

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
