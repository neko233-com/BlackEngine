# BlackEngine-Vegetation

纯 Wang 的植被散布与渲染数据包。使用 +Y 向上、XZ 地面和世界单位。适合生成草丛、灌木和随水流摆动的海草。基础库不依赖图形后端。项目提供网格、材质和绘制命令。

## 海床示例

同级项目在 `wang.toml` 中声明相对路径。

```toml
[dependencies]
veg = { path = "../BlackEngine-Vegetation" }
```

```wang
import veg;
@Version("1")

@Test
fn Shoal(){
    const patch=veg.Reef(233,-5.0,-1.2,-2.0,10.0,5.0);
    Assert(patch.ok);
    const camera=veg.Camera(0.0,0.0,8.25);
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
4. `const grass=veg.SpeciesRule(7);` 创建默认物种。可编辑 `density` 千分比、`minY/maxY`、`maxSlope`、`minHeight/maxHeight`、`minWidth/maxWidth`、`flex`、`blades` 和 `rgb`。`plot.Add(grass)` 保存副本，后续用 `plot.Replace(grass)` 按同一 ID 更新。最多 8 个物种，ID 1–4095。宽高 0.001–128，最大坡度 0–1000，柔度 0–1，叶数 1–64。
5. `veg.Build(plot,budget)` 在每格为每个物种独立生成一个候选，按两种密度的乘积筛选。最多 32768 个候选，允许发布的预算为 1–4096 丛。超限返回 `ok=false`、`error="instance_budget"` 和空数组。编辑方法返回假时读取 `plot.error`，错误候选不会覆盖旧值。仅将成功构建的结果替换到场景。

实例 ID 由地块坐标、物种 ID、行和列组成。相同世界内需要唯一地块坐标。种子、尺寸和密度影响生成结果，但不改变同一格的身份。重新加载无需保留全局随机状态。调用方只读构建结果，禁止从外部修改内部列表。

## 镜头与批次

`Camera(x,y,z)` 默认在根部距离 8、18、36 切换三个 LOD 并剔除远景，边界迟滞 `margin=0.75`。可编辑 `near/far/limit/margin`。首个阈值必须大于非负迟滞，相邻差必须大于两倍迟滞。初次选择按标称距离，此后超出迟滞带才切换。

只传相机位置时按距离筛选。启用视锥时用 `view.Plane(index,a,b,c,d)` 设置全部 6 个朝内的世界平面，内部满足 ax+by+cz+d ≥ 0。边界相交的丛保留，包围盒涵盖整丛和允许的最大横向摆幅。渲染器的模型也应遵守该尺寸约定。相机或平面无效时检查返回值。部分视锥调用 `patch.Select(view)` 返回假，保留上一次分组。更新时复用批次缓冲，多个镜头同时持有结果需独立 Patch。

## 从可见批次生成叶片网格

[GrassMesh.wang](src/GrassMesh.wang) 是可选的带状叶片生成器。先调用 `patch.Select(view)`，再用 `grass.Required(patch,budget)` 查询顶点数。返回 -1 表示选择数据无效或超过预算。调用 `grass.New(capacity)` 分配缓冲，容量为 1 到 1048576 个顶点。检查 `ok` 后用 `buffer.Fill(patch)` 写入。容量不足时返回 false 并保留先前内容。提交 `buffer.data` 的前 `buffer.used` 字节，绘制 `buffer.vertices` 个顶点。结束后显式调用 `Dispose()`。

每个四边形展开为 6 个三角形顶点。LOD 0 保留全部叶片，每叶 4 段。LOD 1 叶数减半向上取整，每叶 2 段。LOD 2 保留一叶一段。每个顶点 64 字节，按下表排列四组 float4。

| 字节偏移 | 属性 | 内容 |
| ---: | --- | --- |
| 0 | Position | 根部 XYZ 和归一化高度 t |
| 16 | Color | RGB 和常数 1 |
| 32 | TexCoord0 | 朝向角、当前叶高、丛宽、边侧 |
| 48 | TexCoord1 | 相位、柔度、物种 ID、丛高 |

选择、LOD 或构型变化后再生成网格。将 `grass.Deform()` 返回的 GLSL 拼入顶点着色器，调用 `grassPosition(base,shape,motion,flow)`。前三项取 Position、TexCoord0、TexCoord1，最后一项为时间秒数和 XZ 水流。水流引起的偏移随 t² 增长，根部固定。不要重复叠加 CPU 算出的叶尖位移。

[Tidal Garden](../../examples/TidalGarden/README.md) 使用[独立配置的地块](../../examples/TidalGarden/src/Content.wang)，种子 233，25×10 格，包含矮海草和阔叶藻，带密度遮罩和六面视锥。它分配 65536 个顶点的缓冲，视角或尺寸改变时重建并上传。顶点着色器用当前和上次时间分别求位置，水流为 (0.32, 0.08)，为后处理生成运动信息。这里提交的是批量展开的三角形，未使用硬件实例化绘制命令。

## 复验

在 BlackEngine 根目录用 pwsh 7 执行。SDK 与编辑测试独立运行。[引擎联测](tests/Engine.test.wang)读取实际 Q8 高度表并将 `WindSample` 的两个水平分量除以 256 后映射到 XZ。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$cache=Join-Path $PWD "build/native-tests"
Push-Location packages/BlackEngine-Vegetation
try {
    foreach ($name in @("Vegetation","Editing","Engine","GrassMesh")) {
        $test="tests/$name.test.wang"
        Invoke-BeProcess $w @("check",$test,"--ownership") 50
        Invoke-BeProcess $w @("test",$test,"--strict") 90
        Invoke-BeProcess $w @("test",$test,"--strict","--native","--native-cache-dir",$cache) 90
    }
    Invoke-BeProcess $w @("run","examples/Reef.wang") 50
    $run=New-BeRunCache
    try {
        $app=Invoke-BeBuildBin $w "examples/Reef.wang" $run.FullName -ExtraArgs @("--backend","native","--no-plugins") -TimeoutSeconds 90
        Invoke-BeProcess $app.Exe.FullName @() 30
    } finally { Close-BeRunCache $run }
} finally { Pop-Location }
```

macOS 本机首次 CPU 验收严格所有权通过，VM 和 native 各通过 8 个用例。独立 Reef 示例两端各输出 108 丛草、21 丛藻、4 个可见组、129 个实例，按批次顺序计算的编号与毫米叶尖摘要为 941388173。这些数量只对应上面的 Reef 配置。

另一次 M4 原生离屏验收在 Tidal Garden 的 1920×1080 画面开关植被，超过 100 个像素的 RGB 变化，确认实际绘制可见。实时帧率、Windows、Linux 和移动端尚未验证。
