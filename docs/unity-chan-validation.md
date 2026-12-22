<!-- BlackEngine — Unity-chan equivalent validation. Written by the validation lane. -->
# Unity-chan 等价验证（程序化 fixture）

## 结论边界（先读）

- **真实素材另测**。已使用本机提供的 UnityChan 1.4.0 包验证 [CLI 资源提取、贴图转换和项目读回](portable-art.md#真实包复验)以及 [Demo3D 原生 FBX 角色、待机和跑步](../examples/ChronoArena/Character.md)。包与导出素材均未纳入版本控制。下文的程序化样例没有使用该包。
- 本文验证的是**引擎的角色渲染链路**：显式骨架父链矩阵、toon 分级着色、描边、相机投影、
  姿势切换、确定性帧哈希、PNG 落盘与回读校验。
- **不代表真资产兼容**：通过本验证不能推出真 Unity-chan 的 FBX/skinning/材质在该引擎上
  已接通；它只证明用确定性几何/骨架 fixture 走的同一条软件 3D 管线是可复现且非黑的。
- **[planned] 真 skeletal mesh / skinning 接线**：只读参考 `src\render\Skin.wang`
  （`Skeleton` / `Skin` / `SkinnedMesh` / `deform()`）。需要真实模型与许可到位后，
  把本 fixture 的骨骼段替换为 skinned mesh，再做一次等价验收。本次不修改该文件。

## 实现范围

| 文件 | 作用 |
|---|---|
| `src\graphics\UnityChanProbe.wang` | `UcCharacter` / `UcRenderer` 逻辑 / `UcProbe` 全部公开 API（PascalCase） |
| `tests\UnityChanProbe.test.wang` | 双端测试（解释器 + native AOT） |
| `build\shots\unitychan-idle.png` | idle 姿势参考帧 |
| `build\shots\unitychan-walk.png` | walk 姿势参考帧 |
| `build\shots\unitychan-victory.png` | victory 姿势参考帧 |

其他文件只读；未改动 `docs\interface-lock.md`：本车道没有修改任何冻结签名，只新增模块。
未触碰 anime3d demo / 物理车道 / spine43。没有 git 写操作。

## fixture 内容（全部程序化生成）

- **显式骨架**（15 骨，父索引恒小于子索引，前向一遍累乘）：
  `root → torso → head`；`torso → upperArmL/R → lowerArmL/R`；
  `torso → upperLegL/R → lowerLegL/R`；`head → hair0/hair1/hair2`；`head → face`。
  局部 TRS 用 `bmath.mat4_trs`，父链用 `bmath.mat4_mul`，矩阵只读，不缓存可变全局。
- **几何**：每段为带 6 个面的盒（12 三角），头发为 3 条细盒，脸为 1 个四边形。
- **二次元风格占位**：校服蓝上衣、红色下装、深色头发、肤色四肢；没有复制任何角色的
  美术资源。
- **表情纹理占位**：运行时生成 4×4 图像（肤色 + 双眼 + 嘴），经 `texture_bc.encode_image`
  编成 BC1，再由 `render/Raster.wang` 的 textured 路径采样。这是纯程序化占位纹理。
- **toon ramp**：`shade.lambert` → 三档量化（0.38 / 0.70 / 1.0）；ambient 0.2 由 raster
  在阴影乘算后加回。
- **描边**：先画放大 0.035 的 12 条盒边线（暗色），再画受光面；边缘外的线保留为轮廓。
  线框描边比 inverted hull 便宜得多，解释器单帧三角数从 314 降到 64~68。
- **相机**：`UcCameraDefault` 为 eye (0, 1.02, 3.35) / target (0, 0.92, 0) / fov 48°；
  用 `bmath.mat4_look_at` + `mat4_perspective` 投影。支持 96×96 与 128×128。
- **姿势**：`idle` / `walk` / `jump` / `victory`。姿势是 (骨骼名, pose id) 的纯函数，
  只叠加局部旋转/位移；无墙钟、无随机源，双跑同哈希。

## UcProbe 契约

输入 `UcProbeInput { poses, camera, width, height, save_png }`；
输出 `UcReport { frames, triangles, nonblack, hashes, hashes_run2, pose_ok, hash_stable, png_ok, detail }`。

每个姿势：清屏为纯黑 → 渲染 → `image.frame_hash`（第一跑）→ 重新清屏渲染 →
第二跑 hash；`save_png=true` 时把第一跑写入 `build\shots\unitychan-<pose>.png`，
并回读校验：PNG 签名/IHDR、8-bit RGB、非黑、以及解码后 `frame_hash` 与第一跑 hash
完全一致。回读器只使用 `fs.read_bytes`（`VisualVerify.wang` 依赖 native AOT 不支持的
`Fs.Exists`，所以本模块自带等价解码器）。任一不符即 `png_ok=false` / `hash_stable=false`。
本车道只让 idle/walk/victory 三个姿势落盘；jump 只做内存验证。

## 验证命令（单文件，不跑全量）

```powershell
$wang = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
cd "C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine"

& $wang check src\graphics\UnityChanProbe.wang
& $wang check tests\UnityChanProbe.test.wang
& $wang test tests\UnityChanProbe.test.wang -j 1 -v          # 解释器
& $wang test tests\UnityChanProbe.test.wang -j 1 -v --native # native AOT
```

Vulkan 不需要：fixture 走纯软件光栅，没有窗口与 present。

native AOT 兼容性：本模块避开 `Math.Pi` / `Math.Cos` / `Math.Sin` / `Math.Tan` /
`Math.Sqrt` / `List.Join` / `Fs.Exists`（这些在 native AOT 下均 unsupported），改用常量、
Taylor 三角近似、Newton sqrt、平衡字符串拼接和直接 `fs.read_bytes`。

## 数字证据

### native AOT（`wang test ... --native`，本机实测）

```
bones=15 poses=4 head_y=1.5 walk_leg_m0=-0.9010034442423545
96x96 triangles=68 drawn=68 pixels=1434 nonblack=1735 outline_px=385 warm_px=424
  hash1=-4396941345960720 hash2=-4396941345960720
frames=3 triangles=208 nonblack=5339 pose_ok=true hash_stable=true png_ok=true
  hashes=-4396941345960720,8451361087514213,1799959397619641
idle:  png ok=true bytes=27812 w=96 h=96 hash=-4396941345960720  nonblack=1735
walk:  png ok=true bytes=27812 w=96 h=96 hash= 8451361087514213  nonblack=1762
victory:png ok=true bytes=27812 w=96 h=96 hash= 1799959397619641  nonblack=1842
jump:  frames=1 triangles=64 nonblack=1673 pose_ok=true hash_stable=true
camera_default_hash=-4396941345960720 camera_moved_hash=2491649528008075
128x128 triangles=68 nonblack=2978 hash=6281855614873813
native: 5 passed, 0 failed, 0 unsupported, 1 file(s)
```

### 解释器（`wang test ... -j 1 -v`，本机实测）

```
bones=15 poses=4 head_y=1.5 walk_leg_m0=-0.9010034442423545
96x96 triangles=68 drawn=68 pixels=1434 nonblack=1735 outline_px=385 warm_px=424
  hash1=-4396941345960720 hash2=-4396941345960720
frames=3 triangles=208 nonblack=5339 pose_ok=true hash_stable=true png_ok=true
  hashes=-4396941345960720,8451361087514213,1799959397619641
idle:  png ok=true bytes=27812 hash=-4396941345960720 nonblack=1735
walk:  png ok=true bytes=27812 hash= 8451361087514213 nonblack=1762
victory:png ok=true bytes=27812 hash= 1799959397619641 nonblack=1842
jump:  frames=1 triangles=64 nonblack=1673 pose_ok=true hash_stable=true
camera_default_hash=-4396941345960720 camera_moved_hash=2491649528008075
128x128 triangles=68 nonblack=2978 hash=6281855614873813
result: 5 passed, 0 skipped, 0 failed, 5 total
```

**双端一致**：解释器与 native 的 96x96 / 128x128 / 三姿势 / jump 的 `frame_hash`
逐项相同，且各自双跑一致。三个姿势 hash 两两不同，证明姿势切换真的改变了投影画面。

关键量：`triangles` / `drawn` / `pixels` / `nonblack` / `outline_px` / 双跑 `hash` /
三姿势 hash 两两不同 / 三张 PNG 回读 `ok=true error=`。

## 已知限制

- 只有 3D 渲染链路等价；没有顶点蒙皮、骨骼动画曲线导入、法线贴图、真实材质系统。
- 盒式几何不能代表真实角色的轮廓或 UV 布局；表情贴图为 4×4 占位。
- PNG 编码为 stored DEFLATE（无压缩），文件较大但逐像素确定。
