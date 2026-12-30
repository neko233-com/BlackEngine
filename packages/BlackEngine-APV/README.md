# BlackEngine APV

这是独立的 Wang 三维光照探针库。CPU 烘焙静态包围盒、点光、天空光和一阶漫反射，场景运行中可按世界坐标与表面法线查询，并在两组光照之间插值。概念参考 [Unity 6 Adaptive Probe Volumes](https://docs.unity3d.com/6000.0/Documentation/Manual/urp/probevolumes-concept.html)。本库使用自有数据格式和六向辐照度表示。

## 接入

```wang
import "src/ProbeVolume.wang" as ProbeVolume;

fn Room() -> ProbeVolume.Volume {
    const v=ProbeVolume.New();
    Assert(v.Bounds(0.0,0.0,0.0,8.0,8.0,8.0));
    Assert(v.Sky(0x353749,0x080c17));
    Assert(v.Box(3.9,0.0,0.0,4.1,8.0,8.0));
    Assert(v.DiffuseBox(0.0,0.0,0.0,8.0,0.1,8.0,0x8bc7c2));
    Assert(v.Light(2.0,6.0,2.0,16.0,0xffc981,0x689cff));
    Assert(v.Bake(3,729));
    return v;
}
```

调用 `v.Sample(x,y,z,nx,ny,nz,t)`。世界坐标向上为 +Y。法线在采样时归一化，`t` 为 0 到 1 的昼夜混合量。返回线性 RGB24 强度，可与材质漫反射相乘。返回 -1 时应由宿主显式处理，不能当白色。越界、零法线、未烘焙、点在实心几何内、无有效角点时均拒绝采样。盒面属于实心区域，表面查询应沿外法线向空气侧偏移少量距离。

## 数据制作

参照 [Room.apv.json](examples/Room.apv.json)。宿主将文件文本传给 `v.Load(text,depth,budget)`。最多 32768 字节。根对象需包含且仅包含四项，键不重复。

| 字段 | 内容 |
| --- | --- |
| bounds | 六个数，依次为最小 XYZ、最大 XYZ |
| sky | 白天、夜间两项十进制 RGB24 |
| boxes | 最多 32 组，每组六个边界数，可附加一个 RGB24 漫反射率。省略时只遮光 |
| lights | 最多 16 组，每组为 XYZ、半径、白天 RGB24、夜间 RGB24 |

程序式编辑写入待烘焙数据，成功调用 `Bake` 后发布。失败时 `error` 给出原因，已有采样结果仍可用。要替换一整套几何，使用新的 Volume 或 `Load`。后者同时替换编辑数据和已烘焙数据，失败两者均不变。

## 预算与边界

- `depth` 为 0 至 5，`budget` 为 8 至 8192 个唯一探针。广度优先八叉树只在光源影响范围或几何边界细分。兄弟与相邻格共享探针。剩余预算不能完成一次完整细分时保留父格并置 `degraded=true`。查询 `cells`、`probeCount`、`invalid` 与 `LevelAt(x,y,z)` 可定位实际分布。
- 六个轴向分别存储日夜 RGB。查询对可见角点做三线性插值并归一化，用法线分量平方混合六向响应。烘焙时遮挡光源到探针的线段，采样时再次检查采样点到探针的线段。每次查询最多遍历八个角点，未新建列表或对象。
- 一阶漫反射按每个盒面中心的辐照度与投影面积近似。大表面可拆成多个小盒。天空光用 +Y 可见性。暂不包含三角网格求交、路径追踪、多次反射、球谐、跨级网格缝合、GPU 体纹理或流式烘焙。遮挡变化需要重新烘焙。低预算和跨级交界处可能出现明暗变化。

## 海底场景的接入方式

[Tidal Garden](../../examples/TidalGarden/README.md) 在 [Garden.Lighting](../../examples/TidalGarden/src/Garden.wang) 中放置一块漫反射海床、两个点光和昼夜天空光。调用 `Bake(3,768)`，其中 768 是唯一探针上限。场景预检要求 `ready=true` 且 `degraded=false`，并检查白天和夜间采样不同。

[World.Sun](../../examples/TidalGarden/src/World.wang) 在 X 为 -2.5 和 2.5、Y 和 Z 为 0 的两个位置，使用朝上的法线采样。两组 RGB 作为着色器参数传入，海草按世界 X 坐标平滑混合。N 键切换昼夜后重置时间历史。这里实际使用了 CPU 烘焙和两个位置的采样，没有向 GPU 上传整张三维体纹理。

## 增量验收

在 BlackEngine 根目录以 pwsh 执行。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
Push-Location packages/BlackEngine-APV
try {
    Invoke-BeProcess $w @('package-graph','src/ProbeVolume.wang') 45
    Invoke-BeProcess $w @('check','src/ProbeVolume.wang','--ownership') 45
    Invoke-BeProcess $w @('test','tests/ProbeVolume.test.wang','ProbeVolume') 45
    Invoke-BeProcess $w @('test','tests/ProbeVolume.test.wang','ProbeVolume','--native') 60
} finally { Pop-Location }
```

macOS Apple M4 上独立包严格检查 0 条诊断，package-graph 包含一个本地模块与内嵌 jsonwire、utf8。六个无窗口用例分别通过 VM 和 native。覆盖方向、三线性插值、所有角点有效时的薄墙遮光、昼夜混合、绿色地板反弹、预算与换场失败保留。

在 Tidal Garden 的 1920×1080 原生离屏验收中，保持相机和姿态相同，禁用探针贡献后通过了超过 1000 个 RGB 像素变化的检查。这项对照验证光照参数实际影响最终画面。GPU 耗时与其他操作系统尚未验证。

## Wang 工具链验收 / Toolchain verification

本包显式声明 Wang 1.0.11，使用官方已发布的 Mac ARM64 CWANG=0 编译器进行了独立严格所有权检查，Source、WBC、Native 各 6/6 测试通过。只验证本库的确定性 CPU 光照探针逻辑，未验证 TidalGarden 的混合依赖图、GUI、物理 GPU 或整个 BlackEngine。

This dependency-free package is qualified independently on the official Wang 1.0.11 Mac ARM64 target: strict ownership check and six passing cases in each of Source, WBC and Native. No full-engine, GUI, physical GPU or other-platform claim.


### Independent named CPU source consumer

The existing immutable [APV source v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/apv-v0.1.0) already exists at bbf0a044; all eight package blobs match the current independent qualified branch source f748d696 exactly. Do not move or republish that tag. Prior official Mac ARM64 strict3 modules/118 functions and six cases each Source/WBC/native remain unchanged (qualification SHA256 `78565bfa0b919aa29c95bade1fdc706ddb97f80ef535e2ff1a785cf4fd4c1568`, all22 raw receipts reverified). The only metadata addition since the original private test snapshot is the engine version sidecar, not a dependency or runtime change.

Separate independent branch-installed named CPU source marker [run52861155588](https://github.com/neko233-com/BlackEngine/actions/runs/52861155588) on exact f748d696: strict119/4 zero diagnostics, one official v3 row and one clean exact source generation, lock SHA256 `3a0a1bc78d7b2acec702d5cdaccefdb7c5738bcfe81b0352fe0726739126d4bf`, qualification SHA256 `18bf29b8392226e5ee98fb6663a8d9ac0f0de92b5bd94323a33e585b5a57e72e`. This exercises only a synthetic CPU probe bake/sample, not a repeated original six tests or separately executed tag install. Existing APV release and global Latest unchanged. No TidalGarden linked graph, physical GPU, renderer or Full engine claim.
