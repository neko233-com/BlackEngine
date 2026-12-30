# BlackEngine-Vegetation

纯 Wang 的植被散布与渲染数据包。使用 +Y 向上、XZ 地面和世界单位。适合生成草丛、灌木和随水流摆动的海草。基础库不依赖图形后端。项目提供网格、材质和绘制命令。

## 海床示例

同级项目在 `wang.toml` 中声明相对路径。

```toml
[dependencies]
Vegetation = { path = "../BlackEngine-Vegetation" }
```

```wang
import Vegetation;
@Version("1")

@Test
fn Shoal(){
    const patch=Vegetation.Reef(233,-5.0,-1.2,-2.0,10.0,5.0);
    Assert(patch.ok);
    const camera=Vegetation.Camera(0.0,0.0,8.25);
    Assert(patch.Flow(0.5,0.32,0.08));
    Assert(patch.Select(camera));
    AssertEq(patch.visible,129);
}
```

`Reef(seed,x,y,z,width,depth)` 从左下角向 +X 和 +Z 展开平地，宽深各 0.5–32 米，每 0.5 米一格，余量向上取整。完整网格每平方米期望 2.16 丛矮海草和 0.48 丛阔叶藻。物种 1 有 7 叶，高 0.22–0.56 米，整丛宽 0.14–0.26 米。物种 2 有 4 叶，高 0.48–0.94 米，整丛宽 0.16–0.32 米。多块同时存在时用 `ReefTile(seed,tileX,tileZ,x,y,z,width,depth)` 分配不同地块坐标。`Reef` 固定使用地块 (0,0)。

[完整示例](examples/Reef.wang)展示如何读取每个非空批次。在 `patch.batches` 中按物种注册顺序和 LOD 0、1、2 排列。只遍历 `batch.indices` 的前 `batch.count` 项，每项都是 `patch.instances` 的索引。预留槽位可能含上帧索引。

每个 `Instance` 提供 `id`、`species`、根部 `x/y/z`、`height/width`、弧度 `yaw/phase`、叶数 `blades`、`rgb` 和横向叶尖偏移 `bendX/bendZ`。先缩放网格并绕 Y 旋转，再按顶点归一化高度 t 加世界位移 `(bendX,0,bendZ) × t²`。根部 t=0 保持固定。`Flow(seconds,vx,vz)` 接受 0 到 10⁹ 秒和各分量在 [-1,1] 的风或水流。暂停时维持原时间。零向量使植被静止。

## 编辑与构建

1. `New(seed,tileX,tileZ,x,y,z,width,depth,cols,rows)` 创建地块。种子范围 0–2147483646，地块坐标各为 -8192–8191，格数各为 1–64。原点各轴绝对值不超过 10⁶，宽深各为 0.001–65536。
2. `plot.Corner(col,row,y)` 编辑格角点。也可用 `plot.HeightsQ8(t.w,t.h,t.heights)` 一次导入引擎 Terrain 高度表，尺寸必须是 (cols+1) × (rows+1)。检查所有值后再替换。根部使用连续双线性插值，坡度按高差除以水平距离计算。视觉坐标与 Q8 查询可能有量化差异。导入绝对高度，不再叠加初始 Y。
3. `plot.Mask(col,row,permille)` 设置每格 0–1000 的密度，0 为禁种区。只约束根部，叶片可能伸入邻格。
4. `const grass=Vegetation.SpeciesRule(7);` 创建默认物种。可编辑 `density` 千分比、`minY/maxY`、`maxSlope`、`minHeight/maxHeight`、`minWidth/maxWidth`、`flex`、`blades` 和 `rgb`。`plot.Add(grass)` 保存副本，后续用 `plot.Replace(grass)` 按同一 ID 更新。最多 8 个物种，ID 1–4095。宽高 0.001–128，最大坡度 0–1000，柔度 0–1，叶数 1–64。
5. `Vegetation.Build(plot,budget)` 在每格为每个物种独立生成一个候选，按两种密度的乘积筛选。最多 32768 个候选，允许发布的预算为 1–4096 丛。超限返回 `ok=false`、`error="instance_budget"` 和空数组。编辑方法返回假时读取 `plot.error`，错误候选不会覆盖旧值。仅将成功构建的结果替换到场景。

实例 ID 由地块坐标、物种 ID、行和列组成。相同世界内需要唯一地块坐标。种子、尺寸和密度影响生成结果，但不改变同一格的身份。重新加载无需保留全局随机状态。调用方只读构建结果，禁止从外部修改内部列表。

## 镜头与批次

`Camera(x,y,z)` 默认在根部距离 8、18、36 切换三个 LOD 并剔除远景，边界迟滞 `margin=0.75`。可编辑 `near/far/limit/margin`。首个阈值必须大于非负迟滞，相邻差必须大于两倍迟滞。初次选择按标称距离，此后超出迟滞带才切换。

只传相机位置时按距离筛选。启用视锥时用 `view.Plane(index,a,b,c,d)` 设置全部 6 个朝内的世界平面，内部满足 ax+by+cz+d ≥ 0。边界相交的丛保留，包围盒涵盖整丛和允许的最大横向摆幅。渲染器的模型也应遵守该尺寸约定。相机或平面无效时检查返回值。部分视锥调用 `patch.Select(view)` 返回假，保留上一次分组。更新时复用批次缓冲，多个镜头同时持有结果需独立 Patch。

## 从可见批次生成叶片网格

[GrassMesh.wang](src/GrassMesh.wang) 是可选的带状叶片生成器。先调用 `patch.Select(view)`，再用 `GrassMesh.Required(patch,budget)` 查询顶点数。返回 -1 表示选择数据无效或超过预算。容量为 1 到 1048576 个顶点。调用方独占持有可复用字节缓冲：`var storage=Bytes.New(GrassMesh.RequiredBytes(capacity));`（返回 0 表示无效容量），再调用自由函数 `GrassMesh.Fill(storage,patch,capacity)`。检查返回的标量记录 `Ok/Vertices/Used`。缓冲长度或容量、输入选择无效时先拒绝，不修改已有字节；成功只写 `Used` 字节前缀，尾部保持原值。没有保留指针、隐藏的整帧复制或库内部缓冲。调用方在不再使用时直接丢弃所有权或 `storage=Bytes.New(0)`。1.0.11 严格所有权要求可变缓冲保持独占；未来上传 API 必须是真正受检的非保留借用。

每个四边形展开为 6 个三角形顶点。LOD 0 保留全部叶片，每叶 4 段。LOD 1 叶数减半向上取整，每叶 2 段。LOD 2 保留一叶一段。每个顶点 64 字节，按下表排列四组 float4。

| 字节偏移 | 属性 | 内容 |
| ---: | --- | --- |
| 0 | Position | 根部 XYZ 和归一化高度 t |
| 16 | Color | RGB 和常数 1 |
| 32 | TexCoord0 | 朝向角、当前叶高、丛宽、边侧 |
| 48 | TexCoord1 | 相位、柔度、物种 ID、丛高 |

选择、LOD 或构型变化后再生成网格。将 `GrassMesh.Deform()` 返回的 GLSL 拼入顶点着色器，调用 `grassPosition(base,shape,motion,flow)`。前三项取 Position、TexCoord0、TexCoord1，最后一项为时间秒数和 XZ 水流。水流引起的偏移随 t² 增长，根部固定。不要重复叠加 CPU 算出的叶尖位移。

[Tidal Garden](../../examples/TidalGarden/README.md) 可见渲染历史使用原始宿主缓冲上传。当前已移除 GrassMesh 原始指针/Dispose 接口，不提供旧兼容路径；TidalGarden 的 raw glBufferData 调用必须迁移到真实 stock0 typed upload 后另行验收。这里没有声称可见或 GPU 运行通过。

## 复验

当前 Wang 1.0.11 / BlackEngine >=0.5.0（最低要求，不代表未来版本已验证）。官方 Mac ARM64，CWANG=0，三个独立纯测试文件 Editing 2、Vegetation 4、GrassMesh 1，Source/WBC/native 各 7/7，未启用实际 GPU。GrassMesh 与迁移前独立 native 原样字节黄金值一致：近景672顶点43008字节 SHA256 6392ad0be829863ae34f903081f571152f0c9b8fbb34d9e6da3910137abb0034；远景24顶点1536字节 SHA256 45b701d5880790c152bfd89895cfe4a1ca45b71a6d68a9c47e4473205d8a1f98。短缓冲、错误容量、零可见、重复填充和丢弃所有者均有实际检查。

在本包目录中使用经官方摘要核验的 Wang 1.0.11，对三个文件分别执行：

```sh
wang check tests/GrassMesh.test.wang --ownership
wang test tests/GrassMesh.test.wang --strict -j1
wang test tests/GrassMesh.test.wang --strict -j1 --wbc
wang test tests/GrassMesh.test.wang --strict -j1 --native
```

Editing 与 Vegetation 使用相同命令，分别替换文件名。另在官方 1.0.11 精确引擎 Terrain/Wind/Image/Png/Deflate 源码图执行 Engine.test.wang：严格所有权 0 诊断（7 模块、114 函数），两项联测 Source/WBC/native 各 2/2（实际 Q8 地形高度与风样本、错误诊断接收者）。与上述独立七项合计每后端 9/9。可见 TidalGarden 和 Reef 示例整个当前依赖图尚未重新验收，不计入该范围。
