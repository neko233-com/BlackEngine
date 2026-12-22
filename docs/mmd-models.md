# 导入 PMX、PMD 和预览 VMD 动作

只想检查本地文件时，可直接用 [Model Studio](../examples/ModelStudio/README.md)。在引擎根目录运行下列命令，将示例路径换成本机文件。`check` 和 `proof` 也可加 `--motion`。这些入口不改原文件，不创建工程 GUID。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 model check './Characters/Actor.pmx'
pwsh -NoProfile -File ./tools/be.ps1 model proof './Characters/Actor.pmx'
pwsh -NoProfile -File ./tools/be.ps1 model play './Characters/Actor.pmx' --motion './Motions/Idle.vmd'
```

| 入口 | 动作和材质 | 主要限制 |
| --- | --- | --- |
| Model Studio | 显式 VMD，无动作时尝试程序待机。要求所引用的漫反射图齐全 | 模型和动作各 64 MiB，按材质拆分后最多 500,000 个顶点 |
| Project → Inspector | 同名 VMD，可选贴图。没有动作时显示静态绑定姿势 | 模型和动作各 16 MiB，最多 262,144 个源顶点和 262,144 个三角形 |
| `asset mmd` | 在工程中校验模型，按需校验显式 VMD 和贴图，成功后补 GUID | 模型和动作各 64 MiB，不启动 GPU |
| 3D 场景视口与静态烘焙 | 绑定姿势的几何与场景节点颜色 | 单文件 16 MiB，最多 65,536 个顶点和 65,536 个三角形，另受场景总预算约束 |

各入口还受[格式解析器](../packages/wang-mmd/README.md)自身限制。Inspector 的 MMD 预览容量与静态场景、OBJ 和 GLB 分开。一个在 Inspector 可看的角色可能超出场景预算。

## 在编辑器查看模型

将模型放在工程的 `assets/` 下。在 Project 面板输入 `t:Model`、`t:pmx` 或 `t:pmd`，选中模型并按 Enter。Inspector 显示几何、骨骼、材质和预览状态。拖动旋转、滚轮缩放。光照模式根据材质段显示漫反射颜色，半透明材质按不透明显示并提示。线框和法线模式沿用统一诊断色。检查器保留源单位，翻转 Z 和三角形绕序。

## 给模型添加漫反射 PNG

Inspector、Model Studio 和 `asset mmd --textures` 按以下顺序选择同一组素材。移动模型时也要移动相应的图组。

1. **编号图优先。** 在模型旁按完整文件名、源槽号和 `.png` 命名。若 `Sail.PMX` 的材质只使用槽 2 和槽 0，放入 `Sail.PMX.2.png` 和 `Sail.PMX.0.png`。一旦出现任一使用中槽的编号图，就必须提供整套编号图，不能用命名图补缺。
2. **没有编号图时匹配命名图。** 模型内的 `textures/face.png` 或 `textures\face.png` 只作为目录清单中的查找键。宿主枚举模型旁的 `textures` 目录，按实际大小写核对单层 PNG 文件名。支持中文文件名。绝对路径、上级目录、多级子目录、链接和无效键均不可用。详见[名称校验](../src/render/MmdTextures.wang)。

检查器在光照模式下用材质色调制贴图，支持 UV 双线性采样和重复寻址。预览只使用 RGB。线框和法线保持原有诊断色。每组最多 16 个实际引用的槽，使用非交错 RGB8 或 RGBA8 PNG。单边最多 4096，单张最多 16 MiB，整组最多 32 MiB。上述三个预览入口允许解码后合计最多 83,886,080 个像素，常规 `SkinUpload.TryPrepare` 仍限 16,777,216 个像素。

在同一模型中替换图片时，检查器比较文件大小和修改时间，同一来源只读取改动的图片。失败时保留上一组可用贴图并提示原因，下次成功后整组替换。初次加载不完整时使用材质色。移除全部编号图且没有命名图目录时恢复材质色。已应用的命名图目录意外消失时保留上一组并提示。只改贴图不会重置动作。若外部工具保留了原文件大小和时间戳，点「重载」重新读取。`Diagnostics` 的 `diffuseFiles` 按材质首次使用的顺序列出源槽号和尺寸，另有 `textureError`、`retainedMaps` 和 `textureReads`。

## 同名 VMD 预览

把 `Sail.vmd` 放到 `Sail.pmx` 或 `Sail.pmd` 旁边。文件名匹配后使用现有时间轴播放、暂停、拖动或按 30 帧时间基准单步。隐藏检查器会暂停。添加、修改或移走动作文件会刷新预览。不能跟随指向工程外的链接，也不会执行脚本或读取模型内的纹理路径。模型损坏时清除旧预览。只损坏动作、无法匹配骨骼、变形超限或含 SDEF/QDEF 时保留静态姿势并显示原因。

对 PMX，先把 VMD 的 CP932 骨名转为 Unicode。PMD 与 VMD 使用保留原始字节的标签。一个目标匹配多条轨道、名称歧义或存在未知骨骼时拒绝绑定。需要重命名时用运行时的 `BindMapped`。当前只播放骨骼轨道，不播放表情、IK、物理、相机和光源。OBJ 与 GLB 的 `.clip` 根节点预览仍走原入口。

## 将选中的模型应用到场景

先用下方 `asset mmd` 命令为模型生成 `.meta`。在可编辑的 3D 场景中选一个对象，在 Project 面板选中模型，点击 GUID 旁的「应用」。场景的 `mesh` 保存 `guid:` 加原始模型的 32 位标识符，`meshIndex` 为 0。直接写入 PMX 或 PMD 路径会被拒绝。移动时保留原始 `.meta` 即可继续使用同一引用。

应用时会重新检查项目内 GUID 和模型文件。[MmdStatic](../src/render/MmdStatic.wang) 在内存中将绑定姿势转换为一个静态网格，场景使用节点颜色，不在工程内生成 GLB，也不加载源材质、骨骼或动作。如果模型缺失、损坏、格式与扩展名不符，或同一 GUID 有多个所有者，场景保留上一次有效的几何数据。

## 检查工程资产并保留 GUID

在仓库根目录运行以下命令。将 `./MyGame` 换成含 `blackengine.project.json` 的工程，将模型路径换成工程内的相对路径。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset mmd ./MyGame assets/Sail.PMX
pwsh -NoProfile -File ./tools/be.ps1 asset mmd ./MyGame assets/Sail.PMX --motion assets/Sail.vmd
pwsh -NoProfile -File ./tools/be.ps1 asset mmd ./MyGame assets/Sail.PMX --motion assets/Sail.vmd --textures
pwsh -NoProfile -File ./tools/be.ps1 asset mmd ./MyGame assets/Boat.pmd
pwsh -NoProfile -File ./tools/be.ps1 asset move ./MyGame assets/Sail.PMX assets/fleet/Moved.PMX
pwsh -NoProfile -File ./tools/be.ps1 asset mmd ./MyGame assets/fleet/Moved.PMX
```

命令会先检查项目路径、扩展名、文件头与内容，再通过 [MmdSkin](../src/render/MmdSkin.wang) 和 [SkinUpload.TryPrepareBudget](../src/render/SkinUpload.wang) 验证绑定姿势及分批。成功后会执行工程级 `asset ensure`，为工程资产补齐缺失的 `.meta`。需要保留 GUID 时，请使用 `asset move` 连同侧车文件一起移动。该命令只移动所选资产和自己的 `.meta`，同名动作和相关贴图应单独处理。移动后可对照 `guid`、`sha256` 和 `fingerprint`。

输出为一行 `blackengine.mmd/1` JSON。按以下字段判断是否需要补充资源或调整运行时设置。

| 字段 | 含义 |
| --- | --- |
| `container`、`previewOnly` | 输入格式和预览标记。绑定姿势的指纹以 `.preview` 结尾。 |
| `sourceVertices`、`vertices`、`triangles` | 源顶点数、按材质边界拆分后的顶点数和三角形数。 |
| `materials`、`textures`、`loadedTextures` | 材质数、纹理名称槽位数、已加载纹理数。默认命令只用材质色。 |
| `diffuseMaps` | 指定 `--textures` 后按源槽号升序列出实际使用的 PNG，每项含 `slot`、`asset`、`guid`、`sha256`、`bytes`、`width` 和 `height`。 |
| `missingDiffuse` | 引用了漫反射图但预览未绑定图像的有效材质段数。命令不会尝试打开模型内的路径，不能由此判断文件是否存在。 |
| `sdefVertices`、`qdefVertices` | 使用两种特殊蒙皮方式的源顶点数。运行时导入需要显式选择是否接受线性近似。 |
| `joints`、`drawsAt60Joints` | 骨骼总数，以及每批最多 60 个关节时 CPU 准备出的批次数。未提交 GPU 绘制。 |

指定 `--motion` 可以单独选择工程内其他目录的 VMD。CLI 同时验证模型和动作，在时间零点、中点、结束点验证姿态，再生成 GUID。返回的 `motion` 包含独立的 `guid`、`sha256`、`boneTracks`、`durationSeconds`、`poseSamples` 及忽略的非骨骼通道数量。这条命令不写控制器，也不会修改编辑器的同名查找约定。两条路径的指纹分别以 `.preview`、`.preview.motion` 结尾。

`--textures` 可和 `--motion` 组合使用。它要求所有使用中的槽都能加载，并用运行时的 `Import` 与 `TryPrepareBudget` 验证，不启用 SDEF/QDEF 近似。模型、动作、贴图或路径检查失败时不会生成新 `.meta`。通过后沿用 `asset ensure` 的逐文件写入机制，磁盘故障时没有整棵工程的跨文件回滚。`previewOnly` 表示命令不启动 GPU，贴图模式的指纹含实际 PNG 内容。

### 命名贴图与 GUID 复验

在可写的测试工程中放入 `assets/Actor.pmx` 和配套的 `assets/textures/`，不要放编号图。以下命令会为工程中缺少 GUID 的资产创建侧车，再按模型与每张贴图的 GUID 核对实际路径。

```powershell
$project = './MyGame'
$model = & ./tools/be.ps1 asset mmd $project assets/Actor.pmx --textures | ConvertFrom-Json
foreach ($entry in @($model) + @($model.diffuseMaps)) {
    $resolved = & ./tools/be.ps1 asset resolve $project $entry.guid | ConvertFrom-Json
    if ($resolved.path -cne $entry.asset -or $resolved.guid -cne $entry.guid) { throw 'GUID mismatch' }
}
& ./tools/be.ps1 asset verify $project
```

本机 M4 使用 Wang Release（编译器 SHA-256 为 `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F`）在临时工程完成一次无窗口导入。10 个源槽匹配 10 张命名 PNG，共 76,685,824 像素，缺失 0。模型和贴图共 11 个独立 GUID，逐项解析与工程校验均通过。该次 `asset mmd` 耗时 8,200 ms，含检查器准备，不计入渲染帧时间。

仅在临时副本中移走槽 0 的图片，重试得到 `MMD diffuse slot 0 missing or invalid in adjacent textures directory`。恢复图片后，11 份既有侧车及工程清单逐字节不变，11 个源文件和各自副本的内容与修改时间均与导入前一致。受管目录已清理。此项验证不包含窗口或 GPU。

## 从文件到运行时

[独立 wang-mmd 库](../packages/wang-mmd/README.md) 接收字节并解析骨骼、蒙皮和运动轨道。引擎在 [MmdSkin](../src/render/MmdSkin.wang) 中建立父骨先于子骨的遍历顺序、局部绑定变换和逆绑定矩阵，按材质边界拆点。渲染接口与 GLB 共用同一个蒙皮资源、姿态缓冲和上传计划。

1. 静态快照用 `Preview(data)`，无纹理的骨骼预览用 `MotionPreview(data)`。运行时调用 `Import(data,images,false)`，按纹理槽位显式传入可信的 PNG 字节。特殊蒙皮只能由调用方显式选择线性近似。外部贴图不会自行打开。
2. 用 `MmdMotion.Bind(model,bytes)` 或 `BindMapped` 绑定一次。用 `SkinPose.TryNew(model.asset)` 为每个实例创建自己的姿态。加载、绑定、姿态三者的 `ok` 都要检查。
3. 播放时调用 `binding.Sample(model.asset,pose,seconds,weight)`，切换时先调用一次 `pose.Hold()` 保留过渡起点。插值由可视时间驱动，不触发战斗 tick。失败不会发布半个姿态。CPU 准备绘制入口为 `SkinUpload.TryPrepare(model.asset,60)`。

没有显式动作时，Model Studio 用 [MmdHumanoid.Identify](../src/render/MmdHumanoid.wang) 识别直立 A 姿势，检查头、颈、上身和两侧上臂、肘、腕的唯一映射、父链和初始方向。识别成功后 `Pose` 按绝对秒数从绑定姿势计算待机，`Reset` 恢复原姿势。不能完整映射但有唯一可用头部锚点时只转头，否则显示静态模型。指定 VMD 后仅使用动作轨道，绑定失败会报错。Inspector 和静态场景不运行这套待机逻辑。

场景静态烘焙只在受管目录把模型转换为临时 GLB，原工程和依赖摘要仍指向 PMX 或 PMD。可用 `pwsh -NoProfile -File ./tools/read-scene.ps1 ./MyGame/assets/main.scene -InspectModels -InspectGltf` 检查引用。将 PMX、PMD、GLB 各一个三角形混合烘焙得到 480 字节，连同侧车把 PMX 移到中文目录后 SHA-256 仍为 `20a1d5e6e7be94e66a15c386934566962c9565ab065dfebea6c379099346dc00`。禁用节点引用的损坏模型也会阻止烘焙，错误指出原文件名并保留上一份输出。

## Model Studio 本机记录

macOS、Apple M4。使用本地授权的 PMX 运行 `be model check` 和 `be model proof`。前者只检查 CPU 数据，后者实际创建离屏 OpenGL 上下文，`report.offscreen=true`，读回目标 1920 × 1080。使用桌面 Full 的预编译程序另跑了 `check`。此处未验证安装后的交互窗口、Windows 或 Linux。

| 检查项 | 结果 |
| --- | --- |
| 几何 | 116,537 个源顶点，按材质拆分为 117,039 个顶点，167,896 个三角形 |
| 骨架与提交 | 219 根骨骼，49 个材质，25 个绘制批次 |
| 漫反射 | 加载 10 张 PNG，按纹理名识别 1 张面部图和 2 张细节图 |
| 固定机位 RGB 变化 | 关闭贴图 175,764 像素，程序待机 85,548 像素，关闭空间抗锯齿 7,423 像素 |
| 上传暂存 | 网格和纹理各分配 1 块，峰值分别为 2,107,360 与 2,097,152 字节 |
| 上传后 CPU 数据 | 解除 306,743,296 字节解码图像的引用。此数值不能用于推算系统内存或 GPU 显存回收量 |

这次取证使用无 VMD 的程序待机。相机固定的三组差异能确认贴图、姿势、空间滤波参与最终合成。该样本不证明任意 VMD 的还原度，也没有测量交互帧率。已验证的 VMD 骨骼播放另见下方小型样本。独立的 [Inspector 探针](../editor/tests/MmdStudioProbe.wang) 在 320 × 400 CPU 缓冲中选择模型、确认无变化刷新没有重复读图、旋转并重新绘制，旋转后覆盖 11,618 个像素。相关 5 个编辑器用例在 VM 和 native 下均通过。

要复验密集模型的 Inspector，无需打开窗口。将 `./MyGame` 和 `assets/Actor.pmx` 换成本机工程与模型。此探针要求所有使用中的漫反射图均可加载。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$null = Get-BeGuiRoot -Editor "$PWD/editor"
$project = (Resolve-Path './MyGame').Path
$wang = Get-Wang
$run = New-BeRunCache
try {
    Push-Location ./editor
    try {
        $entry = 'tests/MmdStudioProbe.wang'
        $probe = Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $PWD.Path -OutDir "$($run.FullName)/probe" -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 140
    } finally { Pop-Location }
    Invoke-BeProcess $probe.Exe.FullName @($project,'assets/Actor.pmx') 120
} finally { Close-BeRunCache $run }
```

第三方文件仅在本机使用。模型、纹理、动作、截图、带源文件摘要和私有路径的命令输出均不随库和桌面应用分发。

## 贴图增量复验

从仓库根目录执行。只改文件读取时单跑以下入口。只改采样时可改跑 `editor/tests/MmdMaps.test.wang` 下受影响的函数。以下均不需要窗口。

```powershell
. ./scripts/guard.ps1
. ./tools/resolve-gui.ps1
$null = Get-BeGuiRoot -Editor "$PWD/editor"
$wang = Get-Wang
$run = New-BeRunCache
try {
    Push-Location ./editor
    try {
        $entry = 'tests/MmdMapInspector.wang'
        Invoke-BeProcess $wang @('check',$entry,'--ownership') 55
        $maps = Invoke-BeBuildBin -Wang $wang -Entry $entry -Root $PWD.Path -OutDir "$($run.FullName)/maps" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 140
    } finally { Pop-Location }
    Push-Location $run.FullName
    try { Invoke-BeProcess $maps.Exe.FullName @() 35 } finally { Pop-Location }
} finally { Close-BeRunCache $run }
```

本机 macOS 的 96×96 原生离屏样本固定在 VMD 500 毫秒处。材质色、成对贴图、单张改动、修复重试的颜色哈希依次为 `137255889`、`1134614821`、`350617038`、`1282944147`。读取计数依次为 0、2、3，损坏批次为 5，重试为 7。损坏期间保留上次画面。移除两张图后还原第一个哈希。另有 PMD 65×65 用例，纯色与贴图哈希分别为 `1951993339`、`1280736561`。线框和法线哈希不受贴图影响。CLI 组合用例加载 3 个槽中的 2 张图、2 条骨骼轨道、采样 3 个时刻，`missingDiffuse=0`。大小写不符、缺件、链接、损坏图像等负例均在生成 GUID 之前拒绝。

## 本机无窗口复验

以下命令使用已准备好的编辑器依赖和本机 Wang 编译器。在仓库根目录运行，临时工程随受管目录一并清理。第一段检查模型导入、CPU 预览和场景几何。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
$run = New-BeRunCache
try {
    Push-Location ./editor
    try {
        foreach ($unit in 'MeshMmd','MeshMmdMotion','MeshMotion','MeshRaster','MeshObj') {
            $test = "tests/$unit.test.wang"
            Invoke-BeProcess $wang @('check',$test,'--ownership') 40
            Invoke-BeProcess $wang @('test',$test,'--strict','-j','1') 90
            Invoke-BeProcess $wang @('test',$test,'--strict','-j','1','--native') 90
        }
        $probe = Invoke-BeBuildBin -Wang $wang -Entry tests/MmdInspector.wang -Root $PWD.Path -OutDir "$($run.FullName)/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 110
        $motion = Invoke-BeBuildBin -Wang $wang -Entry tests/MmdMotionInspector.wang -Root $PWD.Path -OutDir "$($run.FullName)/motion" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 110
        Invoke-BeProcess $wang @('check','tests/MmdScene.wang','--ownership') 40
        $scene = Invoke-BeBuildBin -Wang $wang -Entry tests/MmdScene.wang -Root $PWD.Path -OutDir "$($run.FullName)/scene" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 110
        $glb = Invoke-BeBuildBin -Wang $wang -Entry tests/MeshGlb.wang -Root $PWD.Path -OutDir "$($run.FullName)/glb" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 110
    } finally { Pop-Location }
    Push-Location $run.FullName
    try {
        Invoke-BeProcess $probe.Exe.FullName @() 30
        Invoke-BeProcess $motion.Exe.FullName @() 30
        Invoke-BeProcess $scene.Exe.FullName @() 30
        Invoke-BeProcess $glb.Exe.FullName @('--library') 30
    } finally { Pop-Location }
} finally { Close-BeRunCache $run }
```

macOS 上使用[原创三角帆夹具](../packages/wang-mmd/tests/Fixtures.wang)验证。PMX 和 PMD 都使用 96 × 96 的 CPU 预览缓冲，静态光照、线框、法线分别为 `1573857257`、`2078231031`、`361055139`。500 毫秒时光照为 `137255889`，顶点 1 的平面坐标从 (1, 0) 移至 (1.60355339059, 0.25)，1 秒时为 (2, 0.5)。两材质的 64 × 64 样本绑定日文“腕”骨，动画前后抽样颜色保持 `#A43939` 和 `#395DA4`，回到起点恢复哈希 `135199233`。探针还覆盖同大小文件替换、移走、恢复、链接拒绝和失焦暂停。

检查器实例持有拖动状态，工作区在同帧 Tick 消费一次重绘请求。探针验证了旋转后取消能恢复原图、相同视图复用缓冲、静态模型拒绝拖动时间轴，切回带 `.clip` 的 OBJ 后可以定位动画。GLB 的 `Models.Inspect(blob,index)` 返回自有批次列表，列表里的数据指针只在源快照存活时可读。检查器先复制几何，再释放快照。GLB 探针验证了只读快照、网格切换、预算拒绝、损坏后仍可读取旧场景、修复后替换以及重复释放。

[场景探针](../editor/tests/MmdScene.wang) 通过 32 个模块的严格所有权检查及 macOS 原生验证。探针从 Project 当前行取 GUID，经 `Source.MeshEdit` 和 `Models.Prepare` 在立方体、PMX 和 PMD 之间切换，核对单三角形的顶点、法线和绕序。临时 `main.scene` 落盘后，将模型和侧车一起移到中文目录，原场景仍能加载。另测了只移模型、跨类型 GUID 重复、错误索引、扩展名与头部不符、损坏后保留有效缓冲、修复、重复释放和无 GLB 落盘。

该探针只覆盖历史版本切换所需的场景数据层。完整编辑器的「应用」按钮、保存、撤销和重做需要单独做窗口验收。

第二段用受管的 [CLI 夹具](../tests/MmdCliFixtures.wang) 检查移动前后身份，不改动用户工程。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
$run = New-BeRunCache
try {
    Invoke-BeProcess $wang @('check','src/tools/MmdInspect.wang','--ownership') 40
    $fixtures = Invoke-BeBuildBin -Wang $wang -Entry tests/MmdCliFixtures.wang -Root $PWD.Path -OutDir "$($run.FullName)/bin" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 90
    Push-Location $run.FullName
    try { $dir = Invoke-BeProcess $fixtures.Exe.FullName @() 20 } finally { Pop-Location }
    $project = Join-Path $dir 'models'
    $first = & ./tools/be.ps1 asset mmd $project assets/Sail.PMX | ConvertFrom-Json
    $wind = & ./tools/be.ps1 asset mmd $project assets/Sail.PMX --motion assets/Sail.vmd | ConvertFrom-Json
    if ($wind.motion.boneTracks -ne 2 -or $wind.motion.poseSamples -ne 3) { throw 'Motion preview failed' }
    & ./tools/be.ps1 asset move $project assets/Sail.PMX assets/fleet/Moved.PMX
    $second = & ./tools/be.ps1 asset mmd $project assets/fleet/Moved.PMX | ConvertFrom-Json
    foreach ($field in 'guid','sha256','fingerprint') {
        if ($first.$field -cne $second.$field) { throw "Changed $field" }
    }
    $second | ConvertTo-Json -Compress
} finally { Close-BeRunCache $run }
```

两材质 PMX 从 3 个源顶点拆成 6 个，2 个关节、1 个批次、1 段未绑定漫反射图。移动后指纹仍为 `pmx-494-733382005.preview`。PMX 2.1 样本的 SDEF、QDEF 各 1 个。损坏文件、扩展名与头部不符、错误后缀、越界路径和缺失文件均被拒绝，失败工程未生成侧车文件。

依赖边界可用 `pwsh -NoProfile -File ./tools/test-wang-gui.ps1 -SourceOnly` 检查。本机通过 9 个 GUI 单元和 138 个编辑器单元的源文件检查。独立临时目录、离线安装源码目录两种布局中的 MMD 适配均通过严格检查。Windows 安装清单只做了静态路径、组件引用、哈希和缺件拒绝验证。

以上工程夹具覆盖数据与软件绘制。独立角色预览的 GPU 读回见 [Model Studio 本机记录](#model-studio-本机记录)。可在 `editor/` 下用 `Invoke-BeProcess $wang @('check','src/MeshInspector.wang','--ownership') 40` 检查模型面板的全部依赖。
