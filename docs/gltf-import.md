# glTF / GLB 资产导入校验

`packages/wang-gltf` 的通用解析层基于 `neko233-com/wang-gltf` v0.3.0（tag `9fb5739`）。本仓修改了所有权和数据解码，增加了纯 Wang 的 `SkinnedAsset` 与 `SkinPose`。通用层能解析 glTF 2.0 JSON、GLB 2.0、场景和节点、网格、访问器、材质、纹理、动画、蒙皮和相机等元数据。外部文件由宿主提供。

离线核心实现：`src/tools/GltfInspect.wang`。独立工具工程 `src/tools/gltf-inspect/`（Wang 1.0.11）和原入口均委托同一个实现，不加载无关的根工程 Git 依赖。

```powershell
. ./tools/gltf-tool.ps1
Invoke-GltfInspect ./model.glb
```

- 普通模式使用 `<input.gltf|input.glb>`。外部 buffer URI 按输入文件所在目录读取，仅支持本地路径，缺失、截断或非法长度会返回非零。
- 标准输出单行 JSON：`format=blackengine.gltf-inspect/1`、`ok`、`input`、`container(gltf|glb)`、`version`、`generator`、`scene`、`scenes`、`nodes`、`meshes`、`primitives`、`vertices`、`triangles`、`materials`、`textures`、`images`、`samplers`、`animations`、`skins`、`cameras`、`accessors`、`buffers`、`externalBuffers`（外部 buffer 计数）。
- 坏版本/坏 JSON/坏 GLB 容器或缺失 buffer 以 `Invalid glTF` / `Invalid GLB` / `Invalid glTF buffers` 失败。

## 项目管线入口（推荐）

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset gltf PROJECT assets/models/hero.glb
pwsh -NoProfile -File ./tools/be.ps1 asset gltf PROJECT assets/Warrior.glb --skinned
```

- 输入必须是工程 `assets/` 下的 `.gltf` 或 `.glb` 普通文件，拒绝链接、`..`、`~` 结尾路径组件，单文件上限 64 MiB。
- 外部 buffer 必须位于 `assets/` 内、为普通文件且无链接，拒绝绝对路径/盘符/`..`/反斜杠/空段/`~` 段，单文件与合计均不超过 64 MiB；GLB 携带外部 buffer 直接拒绝。
- 源码工具构建入口为 `src/tools/gltf-inspect/Main.wang`，独立工程无第三方依赖；native AOT 输出在 `build/gltf-inspect/` 下，复用现有构建缓存。安装版应用名仍为 `GltfInspect`，当前阶段未重新验证 Full 打包。
- 校验成功后自动执行 `asset-guid.ps1 -Action ensure` 补齐工程内的 `.meta` 侧车。校验失败不会启动 ensure，已有 GUID 保留。
- 标准输出单行 JSON：`format=blackengine.gltf/1`、`action=inspect`、`asset`、`guid`、`bytes`、`sha256`、`container`、`version`、`generator` 以及 tool 的全部计数摘要。

## 蒙皮 GLB 预检

显式传入 `--skinned` 后，工具和玩家共用 `SkinnedAsset.Read` 与 [SkinUpload.TryPrepare](../src/render/SkinUpload.wang)。要求自包含 GLB、单个内嵌 BIN、一个 skin、至少一个蒙皮网格且每个网格只实例化一次、至少一段动画。允许多个网格和图元。JSON 块上限 4 MiB。仅支持四权重、法线、不透明基色、顶点色以及 UV0 引用的内嵌 RGB8/RGBA8 非交错 PNG。预检会验证静止姿态、生成绘制批次并解码完整图片。静态混合网格、外部资源、额外权重集、变形目标、JPEG 和不支持的贴图会明确报错。详见[格式和限制](../packages/wang-gltf/README.md)。普通 `.gltf` 和 `.glb` 检查仍按原路径执行。

成功时在原有几何计数和 `animations` 总数之外追加以下字段。

- `skinned=true`、`joints` 和 `fingerprint`。指纹按运行时的文件长度与 CRC32 生成，用于匹配姿态数据。工程身份用 `guid`，文件摘要用 `sha256`。
- `texturePixels` 为各纹理槽累计的解码像素数。`drawsAt60Joints` 给出单次绘制最多 60 个关节时的批次数。CLI 不创建图形窗口。
- `clips` 按资源顺序列出至多 32 段的零基 `index`、`name`、`nameOmitted` 和 `durationSeconds`。名字长度超过 Wang 的 `Len() > 128` 限制时返回空串并设置 `nameOmitted=true`。
- `sampledClips` 是实际以完整权重采样第 0 秒的片段数。超过 32 段时 `clipsTruncated=true`，其余片段仍由导入器检查轨道数据。片段起点采样不能覆盖整段插值或 GPU 渲染。

## 测试

```powershell
pwsh -NoProfile -File ./tools/test-gltf-asset.ps1
```

macOS 原生测试使用隔离副本，连同普通资产和场景预算共验证 13 项拒绝。首次成功检查前已验证未知选项、对外部 buffer 的 `.gltf` 使用蒙皮选项、对普通静态 `.glb` 使用蒙皮选项三项拒绝，工程未产生 `.meta`。另在仓根对真实工程执行以下命令，复查后原 `.meta` 字节不变。实测 29 个关节、4,174 个顶点、3,728 个三角形、9 段起始姿态、65,536 个纹理像素、1 个绘制批次。详见[原生 HD 渲染验收](../examples/ChronoArena/FullBody.md)。Windows 和 Linux 未验证。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset gltf examples/ChronoArena assets/Warrior.glb --skinned
```

2026-12-20 macOS：`tools/test-gltf-asset.ps1` 对隔离工程中的外部 `.bin` glTF 与嵌 BIN `.glb` 校验成功（均 3 顶点/1 三角形）、`.meta` 补齐、重复检查 GUID/SHA-256 不变、`be asset verify` 3 资产/3 GUID；7 项资产拒绝（错误扩展名、`..`、目录/文件 `~` 结尾、缺失文件、坏 glTF、buffer URI `../` 穿越且不写 `.meta`）。Wang 单测 `tests/GltfOfficialPackage.test.wang` 覆盖 vendored 包 8/8 VM+native；交叉 suite 在 Windows PE + Wine、Linux ELF 与 macOS Mach-O arm64 三端输出一致（Windows 812,183 B/0.77 MB、Linux 143,824 B/0.14 MB、macOS 272,232 B/0.26 MB）。
## 场景导入预算校验

`tools/read-scene.ps1` 新增可选 switch `-InspectGltf`：遍历场景引用的全部唯一 `.glb` 模型，调用同一 `GltfInspect` native 工具校验格式/缓冲并汇总几何量，默认总预算 **2,000,000 顶点 / 4,000,000 三角形**（可用 `-GltfMaxVertices` / `-GltfMaxTriangles` 调整）。任一模型解析失败或汇总超预算在场景读取阶段直接拒绝（`GLB geometry inspect failed` / `GLB geometry budget exceeded`），不进入烘焙/渲染。

```powershell
pwsh -NoProfile -File ./tools/read-scene.ps1 -Scene assets/models.scene.json -InspectGltf
pwsh -NoProfile -File ./tools/cook-scene.ps1 -Scene assets/models.scene.json -OutFile build/player.bemesh -InspectGltf
```

`tools/cook-scene.ps1` 已透传 `-InspectGltf`（默认关闭以保持既有烘焙路径与测试不变）。`tools/test-gltf-asset.ps1` 追加场景预算断言（合法场景通过、顶点预算 2 拒绝 3 顶点、双模型三角形 2 拒绝上限 1、坏 `.glb` 拒绝），合计 10 项拒绝通过；`assets/models.scene.json` 实测 8 个模型 7,873 顶点 / 13,584 三角形通过并正常烘焙。


## vbuilder 实际资产交接（2027-01-01）

官方 Mac ARM64 Wang 1.0.11、CWANG=0，独立 GltfInspect 工程严格所有权检查通过（17 模块 / 411 函数 / 81 结构体）。实际 vbuilder 生成的 4524 B 自包含蒙皮 GLB，SHA-256 `089d8a783f1d09b0738d1ae5d91bf9d2a2a21635a4ff50641e63f86aacc6f5ce`，通过 Source 与独立 native CLI 的 `--skinned`，两端 JSON 完全一致：24 顶点、12 三角形、1 网格 / skin / 关节 / 动画，采样 `custom_gear_clip` 起点，60 关节预算下 1 批次、0 纹理与外部 buffer。真实 ARM64 native 可执行文件 646640 B，SHA-256 `ef5e2359203dab05ab6e0610d71e2047cbefe6f585bdf44f258318b528e8d10c`。

同一 vbuilder 实际生成的合法 morph GLB（5940 B，SHA-256 `3659c818a5c616ba8e678b6682d661bdef84de30e231e9c4c8d3691fd7525772`）两端明确非零退出：`Invalid skinned GLB: unsupported morph mesh 0`；没有成功 JSON 或元数据侧车，未静默丢弃 morph。原模型哈希不变，本次独占测试副本与编译产物已清理。仅证明上述独立 headless CPU 导入路径；未重新验证项目资产 GUID 管线、PowerShell 调度、Full 打包、GPU/可见渲染或其他平台。


## 双片段 POSITION morph 动画 CPU 参考（2027-01-01）

独立开发工具新增两种显式模式，不改变普通资产检查、`--skinned` 或项目 GUID 管线：

```text
gltf-inspect <input.glb> --animated-position-morph-reference <clip-index> <time-us> <vertex-index>
gltf-inspect <input.glb> --position-morph-reference <clip-index> <time-us> <weight-milli> <vertex-index>
```

首种按 GLB 权重轨道（LINEAR/STEP，无轨道则 node > mesh > 0）采样；第二种故意覆盖为显式标量权重。时间是整数微秒，顶点和片段为零基索引，片段 -1 表示静止姿态且时间须为 0。输入文件上限 8 MiB，选择参数先校验再读文件。输出为独立的 `blackengine.gltf-position-morph-reference/1` CPU 坐标报告，`renderable=false`，不生成元数据侧车。该 opt-in 路径只支持单一稠密 POSITION 目标；可附带全分量均为有限数值零的 NORMAL 目标，不忽略非零法线增量。详见包内说明。

实际交接使用 vbuilder 原生导出逻辑 GlbRig.build / GltfFile.pack 生成的原始 7644 B GLB，SHA-256 `7fad02ebaceff4f9123bd380feed4a26b4778d4a24ea8ed6352a2efa284045ab`。30 顶点、12 三角形、1 关节、2 个命名动画，POSITION 增量为 +0.25 X，90 个 NORMAL 分量均为零，未删除或重写权重/法线轨道。

官方 Mac ARM64 Wang 1.0.11、CWANG=0；独立工具严格所有权检查 17 模块 / 482 函数 / 97 结构体，native Mach-O ARM64 745712 B（SHA-256 `43130dbdd1a87a3a340dbc7d523f58c602734c1330c13662028755188d986ad3`）。同一原始输入的 Source 与 native 三项成功 JSON 均逐字节一致：

| 模式 | 片段 / 时间 | 权重 | 顶点 0 |
| --- | --- | ---: | --- |
| 自动 | custom_shift_x / 750000 µs | 0.5 | (1.125, -1, 1) |
| 自动 | custom_turn_z / 2000000 µs | 0.5 | (1.0000000000000004, 1, 0.875) |
| 显式 | custom_shift_x / 750000 µs | 1 | (1.25, -1, 1) |

两端旧 `--skinned` 仍以 `unsupported morph mesh 0` 拒绝；对不存在文件传入非规范整数 `01` 仍先拒绝参数。两个负例各返回 1，成功标准输出为空。原始模型与副本哈希不变，无侧车，本次消费端独占目录与编译产物已清理（1,525,288 B）。包级另有 3 个相关用例各通过 Source/native（6 次），严格检查 9 模块 / 332 函数 / 72 结构体。既有 WBC 访问器图限制未重复运行。不代表非零法线、GPU/可见渲染、Full 打包、已安装工具或其他平台已经支持。


## Morph CPU 上传数据准备（2027-01-01）

`src/render/MorphUpload.wang` 是独立 CPU 参考桥接：沿用现有 SkinBatches 的蒙皮批次划分逻辑，显式权重模式的独立几何快照不暴露内部 Asset 或纹理内容。每个局部顶点沿用原 80 B 布局，增量单独存放 12 B POSITION 流，索引为 4 B 小端值；跨批次共享的源顶点按同一映射复制两种流。每个批次保留关节映射和纹理索引，几何打包总量上限 64 MiB。每个独立角色可通过 `PackActor` 取得分离的 float32 权重及批次局部关节的三个 vec4 仿射行（48 B/关节，另有 64 MiB 打包上限），不修改共享几何。现有渲染器、shader ABI 均未变；下一阶段仍须实际绑定 GPU 增量流和权重并检查各渲染 pass。

官方 Mac ARM64 Wang 1.0.11、CWANG=0，严格所有权检查 10 模块 / 354 函数 / 81 结构体。两个新用例 Source/native 各 2/2（4 次）。224 B 原创 BIN 的两个三角形在每批最多 2 关节时实际分成两批，共享两个源顶点，联合打包 576 B；两个角色在各自权重 0.5/1、实际关节行平移 2/3 时顶点 X 分别为 3/5，与 CPU 坐标一致。还验证了快照分离、拒绝后状态保留和非法批次。旧根工程中一个直接相关 SkinBatches 用例尝试在实际运行前被既存无关模块别名 `archive`（E_MODULE_ALIAS_CASE）拒绝，未运行原用例；新用例使用同一实质分批算法。WBC 未重复运行。这里只验证 CPU 流与行数据，不代表实际 GPU 提交、纹理上传、画面、安装包或其他平台。
