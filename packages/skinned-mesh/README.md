# SkinnedMeshRenderer

这是可选的桌面 OpenGL 2.1 蒙皮组件。工程与编辑器共用同一个 `wang-gui` 稳定版标签和提交，纯 CPU 解析和采样可以单独使用。示例见[原生独立探针](tests/RendererProbe.wang)和[夕照决斗](../../examples/ChronoArena/src/BodyView.wang)。组件、引擎和 `wang-gltf` 目前使用 BlackEngine 仓内相对路径。

## 接入角色

1. 从受信任的资源组读取模型。`SkinnedAsset.Read(bytes)` 接受[自包含 GLB](../wang-gltf/README.md)。保持成功返回的 `Asset` 只读。每个角色单独使用 [SkeletalAnimator](../../src/animation/SkeletalAnimator.wang) 的 `Player`。
2. 加载阶段调用 [SkinUpload.TryPrepare(asset,60)](../../src/render/SkinUpload.wang)。这一步不需要窗口。检查 `ok` 和 `error`，预检失败时继续使用已安装的资源。这里的 `rest` 要保留绑定姿态。别用它作为角色的播放实例。
3. 在拥有当前 GL 上下文的窗口中调用 `SkinnedMeshRenderer.New(asset,prepared,capacity)`。只上传一次顶点、索引和贴图。`capacity` 为每帧能同时提交的活动姿态数，取 1–4096。绑定姿态另占一槽。所有关节批次的姿态暂存总量上限 64 MiB，上传完成后可释放 CPU 预检结果。
4. 在世界步调用 `actor.Advance`。命中停顿期间保持原角色时钟。每个绘制帧先 `Stage(actor.pose)`，再开启材质作用域。槽位 0 保留给绑定姿态，正值为本帧槽位。姿态来源不匹配、已释放、绘制中或容量已满时返回 -1，已有槽保持有效。

下面使用 `renderer` 表示已创建的实例。`window` 须属于同一当前上下文。`gui.begin_mesh(window)` 会加载默认投影。使用项目相机时，在它返回后设置投影和模型视图矩阵，最后将矩阵模式切回 `GL_MODELVIEW`。

```wang
const slot=renderer.Stage(actor.pose);
Assert(slot>0);
gui.begin_mesh(window);
// 在此设置项目相机。矩阵调用顺序见 RendererProbe.wang。
renderer.Begin();
renderer.Draw(slot,0.0,0.0,1.0,0.0,true,false);
renderer.Finish();
gui.end_mesh();
```

`Draw(slot:int32,x:float64,z:float64,dx:float64,dz:float64,sampleTexture:bool,minimumBlend:bool)` 使用世界 XZ 坐标和归一化的前向向量。默认材质按顶点色、材质基色和可选贴图计算不透明漫反射。无纹理资源使用完整的 1×1 白色采样器，贴图损坏仍会报错。`minimumBlend` 打开最小值混合并关闭深度写入，供自定义平面阴影使用。

同样的槽可以在多次 `Begin()` / `End()` 之间用于多次绘制。`Finish()` 结束尚未关闭的作用域并清空本帧槽位。窗口关闭前调用 `DisposeFor(window)`，错误的窗口返回 false，成功后重复释放返回 true。上传后不切换上下文执行同一个绘制作用域。GL 对象名的删除不提供物理显存回收时间。

## 材质与失败恢复

[SkinShader](src/SkinShader.wang) 的 `Vertex()` 和 `Fragment()` 返回默认源码。自有材质可以给 `VertexPrefix()` 和 `FragmentPrefix()` 追加 `main`。顶点入口调用 `skinVertex(gl_MultiTexCoord2,1.,true)`，片元入口调用 `skinBaseColor(tint)`。`bones[180]` 每关节占三行，`placement` 由 Draw 设置，`image` 采纹理单元 0。业务风格由[项目着色器](../../examples/ChronoArena/src/BodyShader.wang)定义。模型文件不能提供可执行着色器。

链接后，渲染器通过 `glGetActiveUniform` 核对实际生效的参数。驱动优化掉的声明视为缺失。校验在上传网格和贴图之前完成。

| 参数 | 链接后的要求 |
| --- | --- |
| `bones` | `vec4` 数组，至少覆盖所有批次中最大的局部关节数 × 3 行。单关节批次只需 3 行。 |
| `placement` | 单个 `vec4`，依次为 X、Z、朝向 X、朝向 Z。 |
| `mapInfo` | 单个 `vec4`，X 分量决定本批是否采样。 |
| `image` | 单个 `sampler2D`，使用纹理单元 0。 |

当所有批次均未绑定贴图时，可以省略 `mapInfo` 和 `image`。若保留这些参数，类型仍须符合上表。

对于可能失败的替换，调用 `TryCreate(asset,prepared,capacity,vertexSource,fragmentSource)`。检查 `ok` 后再从 `items.Pop()` 取出唯一的新渲染器。输入、编译、链接、参数校验或上传失败时 `items` 为空，读取 `error`，保留原实例。`New` 和 `WithShader` 是要求成功的入口。缺少后端函数会显式报错。

## M4 原生复验

从仓根执行，复用已经核验的 ChronoArena GUI 缓存。探针用程序生成的无贴图三角形检查绑定姿态、移动姿态、不可混用的源、槽容量、状态恢复和第二个窗口的释放隔离。另用内嵌 PNG 的模型检查有贴图批次的参数要求。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$homeBefore = $env:WANG_HOME
$env:WANG_HOME = (Resolve-Path ./examples/ChronoArena/build/wang-home).Path
$lease = New-BeRunCache
Push-Location ./packages/skinned-mesh
try {
    $entry = 'tests/RendererProbe.wang'
    Invoke-BeProcess $w @('check',$entry,'--ownership') 40
    $built = Invoke-BeBuildBin -Wang $w -Entry $entry -Root $PWD.Path -OutDir "$($lease.FullName)/probe" -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120
    Invoke-BeProcess $built.Exe.FullName @() 20
} finally {
    Pop-Location
    Close-BeRunCache $lease
    $env:WANG_HOME = $homeBefore
}
```

Apple M4，1280×720。首轮提交姿态后，9 个已链接的错误材质均被拒绝，涵盖缺失参数、类型错误和调色板过短。原实例继续绘制。第二轮使用刚好 3 行的单关节调色板。两轮共检查 8 个像素，三角形 RGB 为 (166,83,166)，背景为 (16,24,32)。两轮在读回前请求删除 VBO、EBO、纹理和程序，8 个名字均已失效，已提交绘制结果正确。未测其他系统或 GL 上下文丢失。带贴图角色和多批次的一致性见[HD 读回](../../examples/ChronoArena/FullBody.md)。
