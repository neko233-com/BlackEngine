# Spine 4.3 子集（纯 Wang）

`src/lib/spine43.wang` 是可选叶子库：`main.wang` 不导入它，不使用即零字节进入产物。
本模块**不是**官方 Spine runtime 的移植。官方 runtime 是 C/C++/C# 专有 SDK，
与本仓库「100% Wang」硬约束冲突，因此只能实现可验证的确定性子集。

## 已支持（有可执行证据）

| 区域 | 支持范围 |
|---|---|
| JSON 读取 | 自写递归下降解析：对象、数组、字符串（含 `\n` 等常见转义）、十进制数（含指数）、bool/null。`\uXXXX` 显式拒绝。 |
| 骨架元信息 | `skeleton.spine` 必须为 `4.3.x`；`width`/`height` 读入。 |
| bones | `name`、`parent`（必须引用已声明骨骼）、`x`/`y`/`rotation`/`scaleX`/`scaleY`/`shearX`/`shearY`；`transform` 仅 `normal`。 |
| slots | `name`、`bone`、`attachment`、`color`（8 位 `rrggbbaa`）、`blend` 仅 `normal`、`visible` 仅 true。绘制顺序 = slots 声明顺序。 |
| skins | Spine 4.x 数组（也容忍单个对象）；slot 名 → attachment 名 → region 附件。 |
| attachments | 仅 `type: "region"`：`x`/`y`/`width`/`height`/`rotation`/`path`/`color`。UV 由 region 矩形映射到固定 64×64 逻辑页。 |
| 动画 | `bones` 下 `translate` / `rotate` / `scale` / `shear`，`linear` 曲线，key time 必须非降。前后关键帧线性插值，范围外钳制。 |
| 采样 | 8 条 track；`time`、`loop`（按动画时长取模）、`alpha`（量化到 1/1000 整数定点）；旋转按最短角差混合；低 index 先混合。纯 `(state, time)`，无时钟/随机。 |
| 矩阵 | 局部 2D 变换写入 `bmath.Mat4`（只读引用），父子累乘用 `bmath.mat4_mul`，结果复制进预分配 `Pose.world`。 |
| 出图 | 每个 region 两个三角形走最小软件光栅：重心坐标 + UV 采样 + slot/attachment 颜色相乘 + `image.blend`；写入调用方 `image.Image`，`image.frame_hash` 可复现。UI batch 仅支持矩形/glyph，不承载任意三角形，故未走 batch。 |

## 显式拒绝（错误文本清晰，不静默忽略）

| 特性 | 触发方式 | 错误文本片段 |
|---|---|---|
| mesh / weightedmesh 附件 | `"type": "mesh"` | `mesh / weightedmesh attachments unsupported [planned]` |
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

- mesh 权重、顶点索引与三角索引字段已在 `Attachment` 中预留，当前恒为空；[planned] 加权变形网格。
- [planned] IK、transform/path/physics constraint。
- [planned] 事件（callback case id）与 drawOrder / attachment / slot 时间轴。
- [planned] 贝塞尔曲线、`add`/`multiply`/`screen` 混合模式、骨骼 inherit 模式。
- [planned] 真正的 atlas 页 UV 与图集页交换。

## [blocked] / 未验证

- **[blocked] 官方 runtime 兼容认证**：仓库禁止 C/C++/C#/Rust，无法接入 proprietary SDK；不能声称与官方 runtime 完全兼容。
- **[blocked] 官方示例资产验证**：仓库无 `.json` / `.atlas` Spine 资源（只读搜索确认）；测试用内嵌手写 fixture，不冒充官方资产。
- **[blocked] 真实 atlas 采样**：无 atlas 解析器，UV 是 64×64 逻辑页的确定性占位映射。
- **未验证**：真实导出文件的完整字段覆盖、长动画性能、GPU 后端交付（当前仅软件光栅）。

## 使用面

```wang
import "../src/lib/spine43.wang" as spine;
import "../src/core/image.wang" as image;

let r = spine.skeleton_load(json_text);        // r.ok / r.error / r.skel
let st = spine.state_new(r.skel);
spine.state_set_track(st, r.skel, 0, "walk", 0.5, true, 1.0);
spine.state_sample(st, r.skel);
let img = image.image_new(96, 54);
let stats = spine.render(r.skel, st.pose, img, spine.atlas_new(64, 64));
// stats.triangles / pixels / vertices / hash
```

其他公开入口：`skeleton_to_json`、`skeleton_summary`、`bone_index`、`slot_index`、
`animation_index`、`attachment_at`、`world_matrix`、`alpha_to_fixed`。

未改动 `docs/interface-lock.md`：本模块为新增叶子库，未修改任何既有签名。

## 验证证据（2026-12-11，本机 debug 编译器）

命令（Wang 编译器绝对路径）：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\lib\spine43.wang
& $w test tests\spine43.test.wang -j 1
& $w test tests\spine43.test.wang -j 1 --native
```

结果：

- `check`：`ok: 4 module(s), 116 function(s), 24 struct(s)`
- 解释器：`7 passed, 0 skipped, 0 failed, 7 total`
- native AOT：`7 passed, 0 failed, 0 unsupported, 1 file(s)`
- 解析往返：`spine=4.3.35 bones=2 slots=2 skins=1 attachments=2 anims=2 draw_order=2` 两次一致。
- 关键帧插值 @0.5：`root_x=4.0 root_rot=15.0 root_scale=1.1 arm_y=1.0 arm_rot=45.0`
- 层级矩阵 @1.0：`tx=6.8 ty=2.078460969 a=-0.6 point=(6.2,3.11769145)`
- 双 track 混合：`root_rot=52.5 arm_scale=0.875 fixed(0.3333)=333`
- 出图（96×54，解释器和 native 数字完全一致）：`tris=4 verts=8 blended=639 nonbg=559 hash1=-4478078117546396 hash2=-4478078117546396`
- 拒绝用例 11 条：版本 / mesh / path / sequence / IK / transform / events / blend / bezier / 悬空 parent / 畸形 JSON，全部 `ok=false` 且错误文本命中。

性能说明：解释器约 0.33M ops/s，96×54 软件光栅测试约 17 秒；native 同测试毫秒级。
静帧/测试用 96×54，大图动画需要 [planned] 后端光栅化。
