# Spine 4.3 子集（纯 Wang）

`src/lib/spine43.wang` 是可选的骨骼动画库，提供确定性的 JSON 子集解析、姿态采样、矩阵和软件绘制。它不是官方 Spine Runtime，不声称与完整导出格式兼容。

## 独立游戏接入

游戏与 BlackEngine 同级时，在游戏的 `wang.toml` 中添加依赖；若已有 `[dependencies]`，仅添加第二行：

```toml
[dependencies]
spine = { path = "../BlackEngine/packages/spine43" }
```

包 `blackengine-spine43` 0.3.0 的[清单](../packages/spine43/wang.toml)指向同一份引擎实现。构建时需保留引擎源码目录，不能只复制包清单。游戏使用 `import spine;`，无需导入引擎应用、启动编辑器或安装官方 SDK。

以下示例对应独立工程 `../BlackEngine-demo-25D/tests/rig.test.wang`，工作目录为该游戏根目录。骨骼编号、名称和时间断言仅适用于其原创的 `assets/courier.spine.json`。

```wang
import spine;
@version("1")

@test
fn resident_spine_package() {
    let raw = Sys.FsReadText("assets/courier.spine.json");
    let rig = spine.skeleton_load(Json.AsString(Json.Get(raw, "value")));
    if (!rig.ok) { Io.Println(rig.error); }
    Assert(rig.ok);
    AssertEq(rig.skel.bones.Len(), 8);
    let st = spine.state_new(rig.skel);
    Assert(spine.state_set_track(st, rig.skel, 0, "walk", 0.0, true, 1.0));
    Assert(spine.state_sample(st, rig.skel));
    let first = spine.world_matrix(st.pose, rig.skel, 7).m.Get(1);
    Assert(spine.state_set_track(st, rig.skel, 0, "walk", 0.3, true, 1.0));
    Assert(spine.state_sample(st, rig.skel));
    Assert(first < 0.0 && spine.world_matrix(st.pose, rig.skel, 7).m.Get(1) > 0.0);
}
```

实际游戏应检查读取与采样结果，加载失败时报告错误而不是依赖测试断言。其他骨架可用 `bone_index` 按名称定位。25D 的 `src/actors.wang` 读取 region，逐帧采样后调用 `pose_update_world`，将姿态用于游戏自己的纹理精灵和 wang-gui OpenGL 场景。这条 GPU 路径不调用库内的软件光栅器。

## 从项目文件采样纹理四边形

`bounded_load`、`atlas_load` 和 `regions` 仍由同一个 `import spine;` 提供，不引入文件、窗口或 GPU 依赖。下面是把已读取的两个字符串交给包的例子。**外部工程数据使用 `bounded_load`，不要回退到旧的可信数据入口 `skeleton_load`。**

```wang
fn preview(json_text: string, atlas_text: string) {
    let loaded = spine.bounded_load(json_text);
    if (!loaded.ok) { Io.Println(loaded.error); return; }
    let sheet = spine.atlas_load(atlas_text);
    if (!sheet.ok) { Io.Println(sheet.error); return; }
    let rig = loaded.skel;
    let state = spine.state_new(rig);
    if (!spine.state_set_track(state, rig, 0, "wave", 0.5, true, 1.0)) {
        Io.Println(state.error);
        return;
    }
    if (!spine.state_sample(state, rig)) { Io.Println(state.error); return; }
    let batch = spine.regions(rig, state.pose, sheet);
    if (!batch.ok) { Io.Println(batch.error); return; }
    Io.Println(sheet.page + " quads=" + ToString(batch.items.Len()));
}
```

示例中的 `wave` 来自 [测试骨架](../tests/spine_atlas.test.wang)。无动画时跳过 `state_set_track`，直接 `state_sample` 得到初始姿态。更新轨道时间后重新采样，再调用 `spine.regions_into(rig, state.pose, sheet, batch)`，返回 `bool`，原位复用 `batch.items` 和 `Quad`；保留前一帧数值时要自行复制。没有共享全局缓存。

### 两个加载入口的时间轴语义

`bounded_load` 返回 `setup_relative=true` 的骨架。按 [Spine JSON 的 Bone timelines](https://en.esotericsoftware.com/spine-json-format#Bone-timelines)，每条通道先在关键帧间线性插值，然后以骨骼初始局部姿态（setup）为基准计算目标值：

| 通道 | 每帧目标值 | 键内省略分量 |
|---|---|---|
| `translate` | 初始 X/Y 加偏移 | 0 |
| `rotate` | 初始旋转加角度偏移 | 0 |
| `shear` | 初始 X/Y 剪切角各加偏移，分别转动两根局部轴 | 0 |
| `scale` | 初始 X/Y 缩放分别乘倍率，保留符号 | 1 |

例如初始 X 为 10、X 缩放为 2，首帧在第 1 秒，平移 X 键值 4、缩放 X 键值 −2。第 0.5 秒仍为 10、2，第 1 秒为 14、−4。再次采样不会累加上一帧。多轨按编号从低到高混合；高轨缺少某通道、通道为空或未到首帧时，保留低轨已采样的值；没有低轨则保留初始姿态。过末帧保持最后的目标值（启用循环时先折回动画时长）。

旧 `skeleton_load` 用于可信的历史项目（含 25D），`setup_relative=false`，继续使用绝对局部关键帧、首帧前钳制和原有矩阵算法。两者不能当成同一份数据的互换入口。`skeleton_to_json` 保留原始键值，不烘焙初始姿态，不写入加载模式；往返时使用原入口。

### 两种 atlas 写法

```text
kit.png
size: 32,16
pma: false
filter: Linear, Linear
suit/blue
bounds: 2,3,16,12
offsets: 0,0,16,12
cap
  rotate: false
  xy: 24,8
  size: 8,8
  orig: 8,8
  offset: 0,0
  index: -1
```

- 首行非空文本是**同目录 PNG 文件名**，限 128 个 ASCII 字母、数字、下划线、连字符和点；不接受目录、开头的点、连续点或 Windows 设备名。仅支持一页、直通 alpha、未旋转未裁切的具名矩形。页必须有 `size`，每边 1–8192；可选 `pma:false`、`format:RGBA8888`、`repeat:none`、`scale:1`、两个 `Linear` / `Nearest` filter 值。filter 仅校验，不配置渲染器。
- `bounds` 为左、上、宽、高。旧式 `xy` + `size` 等价。`offsets` 或 `orig` / `offset` 若存在，必须描述原尺寸和零偏移。像素整数非负、尺寸为正，矩形不得越界。区域名区分大小写且不能重复，允许 `/` 分组；`index` 不参与寻址。不接受多页、PMA、未知属性、旋转打包、裁切打包和重复字段。
- `Sheet` 的 `ok/error` 指示成败；成功时返回 `page/width/height` 和按区域名索引的 `rects`。失败时不返回可用页。解析器不打开文件。**宿主先限待读文件大小并校验路径位于项目资源目录内（含链接解析），再校验 PNG 头、解码预算、实际像素尺寸和页尺寸一致。** 不按骨架中的 `images` 或附件 `path` 打开文件。

### 输出契约

`regions(skel: Skeleton, pose: Pose, sheet: Sheet) -> Batch` 从当前局部姿态更新世界矩阵，按 slot 顺序输出 `items: List<Quad>`。无附件的 slot 跳过。已有的 `attachment_at` 按皮肤声明顺序取首个匹配；先按 slot 的附件名查找，再按附件 `path` 精确匹配 atlas 区域（省略时用附件 `name`，再回退到附件字典键）。绑定缺失、姿态尺寸不匹配或输出超界时 `ok=false`、`error` 非空、列表清空，不保留部分画面。

| Quad 字段 | 含义 |
|---|---|
| `slot` | 骨架中的 slot 原始下标，从零开始 |
| `left/top/width/height` | 页左上角为原点、向下为正的源像素矩形，**不是**世界尺寸 |
| `rgb/alpha` | slot 与附件各通道相乘再整除 255，RGB 按 `0xRRGGBB` 排列，alpha 为 0–255，未预乘 |
| `x/y` | 世界中心，Y 向上 |
| `xx/xy`、`yx/yy` | 经附件缩放、旋转与骨骼世界变换后的向右半宽向量 R、向上半高向量 U，保留镜像与剪切 |

左上、右上、右下、左下依次是 `中心 − R + U`、`中心 + R + U`、`中心 + R − U`、`中心 − R − U`。转到 Y 向下的 UI 时，中心和两个向量的 Y 分量都要翻转，平移只作用于中心。

### 骨骼蒙皮和三角网格

对混排矩形和网格的骨架，将上例的 `regions` / `regions_into` 换为 `surfaces` / `surfaces_into`。调用前用 `state_sample` 或 `pose_reset` 填好局部姿态。批次顺序、源矩形、颜色与错误处理保持不变。每个附件占一项：

- `indices` 为空时按四边形画。非空时每三个下标组成一面，按序访问 `points`，使用世界坐标 x/y 与矩形内从左上起的归一化 u/v。此时不要使用中心和半轴。点和下标会随下一次采样被覆盖，`influence(point, boneIndex)` 返回该点的骨骼权重，未绑定返回 0。
- 受限入口按 [Spine JSON 的 mesh 定义](https://esotericsoftware.com/spine-json-format) 读取 `type: mesh`。普通顶点给出局部 x/y，跟随 slot 骨骼；加权数据按每点影响数和若干组（骨骼编号、局部 x、局部 y、权重）排列。先各自变换到世界坐标再加权。每点最多 8 根不同骨骼，权重和允许与 1 相差 0.001，不额外归一化。
- 每个数组仍限 512 项，因此普通网格最多 256 点、170 面；权重流含所有计数和元组，可容纳的点更少。仅支持范围 0–1 的 UV，未实现 linkedmesh、deform 时间轴或编辑器 hull/edges 元数据保真。旧 `regions` 遇到 mesh 返回错误；历史 `render` 软件矩形演示跳过 mesh，不代替真实图集路径。

### 受限读取边界

| 数据 | 上限或要求 |
|---|---|
| JSON | 128 KiB UTF-8、16 层容器、8192 个值、每对象 256 项、每数组 512 项、每字符串原文 256 字节；拒绝重复键及会被 `Json.Get` 解释为路径的键（点、方括号、纯数字索引等）。含扩展名的区域名写在 `path` **值**中 |
| 数值 | token 最多 32 字节，整数及小数部分各最多 12 位，指数最多两位且绝对值 ≤12，最终绝对值 ≤1,000,000 |
| 骨架 | 版本 `4.3` 或 `4.3.<数字>`；1–128 根骨骼、父链 ≤32 层、256 个 slot、16 张皮肤、512 个附件；region 宽高必须为正 |
| 动画 | 64 个动画、合计 256 条骨骼通道及 2048 个关键帧，单通道 ≤256 帧；乘倍率后的局部缩放各分量绝对值 ≤1,000,000。rotate 可读 `angle` 或 `value`，受限入口允许省略零时刻的 `time` |
| atlas | 64 KiB UTF-8，4096 行，每行 ≤512 个字符，最多 512 个区域 |
| 世界坐标 | 输出顶点、中心及两根半轴的各分量绝对值 ≤10,000,000，非有限值拒绝 |

## 基础能力（既有验证）

| 区域 | 支持范围 |
|---|---|
| JSON 读取 | 自写递归下降解析：对象、数组、字符串（含 `\n` 等常见转义）、十进制数（含指数）、bool/null。`\uXXXX` 显式拒绝。 |
| 骨架元信息 | `skeleton.spine` 必须为 `4.3.x`；`width`/`height` 读入。 |
| bones | `name`、`parent`（必须引用已声明骨骼）、`x`/`y`/`rotation`/`scaleX`/`scaleY`/`shearX`/`shearY`；`transform` 仅 `normal`。 |
| slots | `name`、`bone`、`attachment`、`color`（8 位 `rrggbbaa`）、`blend` 仅 `normal`、`visible` 仅 true。绘制顺序 = slots 声明顺序。 |
| skins | Spine 4.x 数组（也容忍单个对象）；slot 名 → attachment 名 → region 附件；受限入口另支持 mesh。 |
| attachments | 仅 `type: "region"`：`x`/`y`/`width`/`height`/`rotation`/`scaleX`/`scaleY`/`path`/`color`。旧软件绘制 UV 映射到固定 64×64 逻辑页。 |
| 动画 | `bones` 下 `translate` / `rotate` / `scale` / `shear`，`linear` 曲线，key time 必须非降。前后关键帧线性插值，首帧前行为与加载入口有关。 |
| 采样 | 8 条 track；`time`、`loop`（按动画时长取模）、`alpha`（量化到 1/1000 整数定点）；旋转按最短角差混合；低 index 先混合。纯 `(state, time)`，无时钟/随机。 |
| 矩阵 | 局部 2D 变换写入 `bmath.Mat4`（只读引用），父子累乘用 `bmath.mat4_mul`，结果复制进预分配 `Pose.world`。 |
| 出图 | 每个 region 两个三角形走最小软件光栅：重心坐标 + UV 采样 + slot/attachment 颜色相乘 + `image.blend`；写入调用方 `image.Image`，`image.frame_hash` 可复现。UI batch 仅支持矩形/glyph，不承载任意三角形，故未走 batch。 |

## 显式拒绝（错误文本清晰，不静默忽略）

| 特性 | 触发方式 | 错误文本片段 |
|---|---|---|
| 历史 skeleton_load 的 mesh / weightedmesh 附件 | `"type": "mesh"` | `mesh / weightedmesh attachments unsupported [planned]` |
| path 附件 | `"type": "path"` | `path attachments unsupported [planned]` |
| 序列附件 | 附件内 `"sequence"` 或根级 `"sequences"` | `sequence attachments unsupported [planned]` |
| IK / transform / path / physics 约束 | 根级对应键 | `IK constraints unsupported [planned]` 等 |
| 动画事件 | 动画内 `"events"` | `animation events unsupported [planned]` |
| drawOrder / attachment / deform / slot 时间轴 | 动画内对应键 | 对应 `unsupported [planned]` 错误 |
| 非 `linear` 曲线 | 关键帧 `"curve": "bezier"` | `curve 'bezier' unsupported [planned]` |
| 非 `normal` 混合 / 隐藏 slot / 特殊 bone transform | 对应字段 | `blend mode 'add' unsupported [planned]` 等 |
| 版本不符 | `"spine": "3.8.99"` | `only Spine 4.3.x JSON is supported` |
| 悬空 parent / 未知骨骼、畸形 JSON、尾随数据 | 任意结构错误 | `unknown parent` / `unexpected end of JSON` 等 |

## [planned]

- [planned] linkedmesh 与逐顶点 deform 动画。
- [planned] IK、transform/path/physics constraint。
- [planned] 事件（callback case id）与 drawOrder / attachment / slot 时间轴。
- [planned] 贝塞尔曲线、`add`/`multiply`/`screen` 混合模式、骨骼 inherit 模式。
- [planned] 多页切换、旋转与裁切打包、PMA。

## 边界

- 软件绘制的 `atlas_new(64, 64)` 生成测试纹理，不消费 `Sheet`。单页 `.atlas` 读取只输出矩形与几何，不是 PNG 解码器或官方 SDK。25D 自有纹理映射不是通用 atlas 加载实现。
- 测试数据是引擎内嵌样例与独立游戏原创骨架。未验证官方示例、完整编辑器导出文件、跨平台 GPU 绘制或长动画性能。

其他公开入口：`skeleton_to_json`、`skeleton_summary`、`bone_index`、`slot_index`、
`animation_index`、`attachment_at`、`world_matrix`、`alpha_to_fixed`。

## 单页与受限读取复验

从 BlackEngine 根目录在 pwsh 7 执行：

```powershell
$env:WANG_EXE = (Resolve-Path ../wang/target/release/wang.exe).Path
. ./tools/wang.ps1
$w = Get-Wang
& $w check src/lib/spine43.wang
foreach ($suite in 'tests/spine43.test.wang','tests/spine_atlas.test.wang','tests/spine_streamer.test.wang','tests/spine_mesh_load.test.wang','tests/spine_mesh.test.wang') {
    & $w test $suite -j 1
    & $w test $suite -j 1 --native
}
pwsh -NoProfile -File tools/be.ps1 test
openspec validate --all --strict --no-interactive
# 可选：同级独立游戏
Push-Location ../BlackEngine-demo-25D
try {
    & $w test tests -j 1
    & $w test tests --native -j 1
} finally { Pop-Location }
```

2026-12-13，Windows x64、release CLI：库检查通过。旧骨架 7 项、单页图集与相对时间轴 10 项、程序化主播 3 项，解释器与 native 均通过；后者校验了 idle/talk/wave 三张 128×128 PNG 的非背景像素与不同帧哈希。引擎完整套件两端各 819 通过，解释器 0 跳过，native 117 文件、0 unsupported。独立 25D 工程两端各 3 通过、0 unsupported。单页测试使用手写 JSON 和文本，不加载外部贴图；软件 PNG 回归不代表 Editor GPU 冒烟。

## 历史验证证据（2026-12-12，Windows x64）

从 BlackEngine 根目录运行。最后两项依赖同级 [25D 游戏工程及其依赖](projects.md)，不属于引擎核心测试前置条件。

```powershell
$w = (Resolve-Path ../wang/target/release/wang.exe).Path
& $w check src\lib\spine43.wang
& $w test tests\spine43.test.wang -j 1
& $w test tests\spine43.test.wang -j 1 --native
Push-Location ../BlackEngine-demo-25D
try {
    & $w test tests/rig.test.wang -j 1
    & $w test tests/rig.test.wang -j 1 --native
} finally { Pop-Location }
```

结果：

- `check`：`ok: 4 module(s), 116 function(s), 24 struct(s)`
- 解释器：`7 passed, 0 skipped, 0 failed, 7 total`
- native AOT：`7 passed, 0 failed, 0 unsupported, 1 file(s)`
- 游戏消费测试：解释器和原生各 1/1 通过；8 根骨骼，`walk` 在 0 和 0.3 秒的第 7 号骨骼矩阵分量由负转正。

引擎内嵌样例的既有回归向量（与 25D 的骨架、画面不同）：

- 解析往返：`spine=4.3.35 bones=2 slots=2 skins=1 attachments=2 anims=2 draw_order=2` 两次一致。
- 关键帧插值 @0.5：`root_x=4.0 root_rot=15.0 root_scale=1.1 arm_y=1.0 arm_rot=45.0`
- 层级矩阵 @1.0：`tx=6.8 ty=2.078460969 a=-0.6 point=(6.2,3.11769145)`
- 双 track 混合：`root_rot=52.5 arm_scale=0.875 fixed(0.3333)=333`
- 出图（96×54，解释器和 native 数字完全一致）：`tris=4 verts=8 blended=639 nonbg=559 hash1=-4478078117546396 hash2=-4478078117546396`
- 拒绝用例 11 条：版本 / mesh / path / sequence / IK / transform / events / blend / bezier / 悬空 parent / 畸形 JSON，全部 `ok=false` 且错误文本命中。

96×54 软件绘制检查用于可重复的图像回归，不作为游戏实时帧率或独立 GPU 渲染性能证据。

## 游戏层模块

`src/lib/Spine.wang` 在子集之上提供多轨播放与队列、事件、换装/皮肤/精灵覆盖、槽位颜色、挂点、批次与场景合成、烘焙回放和导入校验；`import Spine;` 即可使用，独立游戏也可通过 `packages/spine` 消费。详见 [Spine 4.3 动画模块](Spine.md)。
