# BlackEngine PostFX

独立 Wang 包。用 `Fragment()` 在全屏三角形或四边形上做一次空间滤波和时间重投影。返回 GLSL 1.20 片元源码，顶点着色器写入 `gl_TexCoord[0].xy`。宿主创建和复用纹理、编译程序、填写运动向量，最后交换历史缓冲。建议在合成 HUD 前执行，避免文字拖影。

## 输入与输出

OpenGL 左下为原点。所有纹理与当前输出同尺寸，像素中心 UV 为 `((x+0.5)/width, (y+0.5)/height)`。绑定独立的输出颜色附件，禁止采样正在写入的目标。关闭混合，保留 alpha 写入，纹理使用 NEAREST 与 CLAMP_TO_EDGE，不用 mip。历史可用两张纹理交替读写。首次绘制也要给采样器绑定完整纹理。

| uniform | 各分量含义 |
| --- | --- |
| `sampler2D uCurrent` | 当前线性 RGB 与归一化线性视深度 A。浮点 RGB 可大于 1，深度范围 0 到 1。浮点附件可令 A 为 -1 标记无效 |
| `sampler2D uHistory` | 上一次成功输出的 RGB 与原始中心深度。深度归一化范围保持一致 |
| `sampler2D uMotion` | RG 为有符号 UV 位移 `currentUV - previousUV`，B 可存同一表面上一姿态的归一化投影深度。使用浮点格式。无可靠对应点时可写 (2,2) 令历史采样越界 |
| `vec4 uFrame` | `(1/width, 1/height, dx, dy)`。zw 在所有像素共用一个位移时生效 |
| `vec4 uTune` | `(空间强度, 历史权重, 绝对深度容差, 可复用历史)`。前三项在 0..1 内，末项为 0 或 1 |
| `vec4 uFlags` | `(逐像素运动图开关, 上一姿态深度开关, 0, 0)`。x 关闭时仅用 uFrame.zw，可把 uMotion 绑到 uCurrent。x 和 y 同时启用时用运动图 B 做历史深度比较，其他情况以当前中心深度比较 |

空间滤波以 3×3 为邻域，按深度差排除另一表面，再根据颜色差降低跨边缘权重。中心、正邻、斜邻的基础权重为 4、2、1。时间滤波按速度回投，越界则拒绝，对历史四个双线性采样点逐个做深度检查，通过者重新归一化。最后把历史 RGB 限制到当前可见邻域的逐通道范围，再按历史权重混合。输出保留当前中心的深度。两强度都为 0、或中心深度无效时输出原样。深度精度、归一化范围和容差会影响遮挡边界。半透明层与透明度需单独处理。

## 历史生命周期

每个视图持有一个 `const h=fx.NewHistory();`。每次提交前调用 `const valid=h.Begin(width,height,camera,frame,enabled);`。宽高、相机代号和渲染帧号均为 int64，帧号从 0 或正数开始。把返回值作为 uTune.w。首次、尺寸或相机变化、跳帧、重复帧、未提交的上一帧、关闭后恢复都会拒绝旧历史。正常绘制并完成纹理交换后才调用 `h.Commit();`，失败时不提交。切镜头、场景重载、投影突变或附件重建时主动调用 `h.Reset();`。

禁用时间效果时传 `enabled=false`，仍可单独使用空间滤波。完全关闭时还需令空间强度为 0 或跳过绘制并重置历史。运动向量需包含相机、角色与采样抖动的实际位移。共用位移只适用于全画面一致的移动。库不生成速度场、抖动序列或几何可见性信息。

## CPU 像素对照

用 `fx.NewImage(width,height)` 建立两个参考帧。以 `image.Set(x,y,r,g,b,depth)` 写入 0 到 1 的 RGB，或用同签名的 `SetLinear` 写入 0 到 65504 的线性 RGB。未写像素深度默认 -1。每边最多 4096 且总计至多 2,097,152 像素，超出返回零尺寸图像。此限制仅适用于 CPU 参考帧。

复用 `const p=fx.NewPixel();`，调用 `p.Resolve(current,history,x,y,dx,dy,spatial,temporal,threshold,valid)`，返回 true 时读取 `p.r`、`p.g`、`p.b`、`p.depth`。是否实际采用历史由 `p.accepted` 指示。输入位置或调参越界时返回 false。分辨率不匹配时仅拒绝历史。Begin、Commit、Reset、Resolve 复用已有状态与标量，不在采样时创建图像或列表。

`tests/PostFX.test.wang` 的 PostMotionAndClamp 以 3×3 图像、中心 UV (0.5,0.5)、速度 (1/3,1/3)、uTune (0,0.5,0.02,1) 演示深度合格但红色超界的历史样本，预期 RGBA 为 (0.6,0.65,0.6,0.5)。对照 GPU 时应使用纹理实际量化后的输入，并考虑目标格式的舍入。

当物体沿视线运动时，使用 `p.ResolveProjected(...,valid,previousDepth)`，在原参数后追加上一姿态的预期深度。负值表示没有可靠对应点，当前像素仍可接受空间滤波。`Resolve` 采用当前中心深度。

## 独立的边缘平滑

`EdgeFragment()` 适合已完成色调映射的不透明画面。GLSL 1.20 中把输入绑定到 `sampler2D preview`，纹理使用最近点采样，`vec4 pixel` 设为 `(1/宽,1/高,强度,0)`。强度范围 0 到 1，0 直接返回原像素。只在横纵两个方向上都有同侧亮度差时混合邻居，保留中心 alpha。该 Pass 不需要深度或历史纹理。

`EdgeCoverage(center,left,right,up,down)` 接受五个亮度值，返回满强度时两个邻居的总权重，范围 0 到 0.32。[边缘测试](tests/EdgeAA.test.wang)覆盖平面、直边、细线及斜边对称性。Model Studio 的[同镜头对照](../../examples/ModelStudio/src/Scene.wang)保持静止姿态与几何不变，只切换最终边缘 Pass。一次 1920×1080 读回得到 `edgePixels=7423`，计数条件是任一 RGB 通道不同。该数字表示影响范围，未测得画质评分或耗时。交互预览用 F 键切换。

## 无窗口复验

在 BlackEngine 仓根运行 pwsh。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
Push-Location packages/BlackEngine-PostFX
try {
    Invoke-BeProcess $w @('package-graph','src/PostFX.wang') 45
    foreach ($name in 'PostFX','EdgeAA') {
        $t="tests/$name.test.wang"
        Invoke-BeProcess $w @('check',$t,'--ownership') 45 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict') 60 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict','--native') 90 -SlotWaitSeconds 30
    }
} finally { Pop-Location }
```

macOS Apple M4 早期 CPU 参考验收通过 VM 与 native 各 5 项，覆盖历史状态、空间边缘、关闭、位移方向、邻域限制、逐点深度拒绝和无效采样。独立边缘测试另通过 VM 和 native 各 2 项。

在 [Tidal Garden](../../examples/TidalGarden/README.md) 的 1920×1080 离屏运行中，实际编译并执行 `Fragment()`，用校准块对照 CPU 的运动、深度拒绝、切镜头与空间滤波结果。色调映射前红、蓝通道分别读回 1.5 和 2.5。相同历史条件下关闭运动场的速度和上一姿态深度后，366406 个像素发生变化。重置历史后与原结果相比，781342 个像素发生变化。尚未验证持续帧时间和物理显示输出。

## Wang 1.0.11 scoped renderer qualification

Actual official Wang 1.0.11 Apple ARM64, `CWANG=0`, empty PATH. Compiler SHA256
`da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`.
Canonical semantic import-only migration; tests retain their original assertions.
Strict ownership checks zero diagnostics on all admitted graphs. `PostFX, EdgeAA`:
Source VM 9/9, WBC 9/9, native 9/9; no failures, skips or unsupported cases.
CPU reference effects/history and shader-source text only; no actual GPU execution or frame-time claim. Earlier receipts above are historical, not current full renderer qualification.

WBC raw receipt SHA256:
- `PostFX-EdgeAA.wbc.json`: `ccb6e4807766e0787438de6957690fc9aece89474e67dea0a5ad5a591191af8a`
- `PostFX-PostFX.wbc.json`: `a606f951a0cb1954da3fa943c3d6097e7f457250c7760d98a433d81a846a9515`
