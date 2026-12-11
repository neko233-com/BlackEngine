# Spine 2D 虚拟主播验证（纯 Wang 程序化 fixture）

## 边界与版权

- 本验证**只使用确定性程序化 fixture**：`src/lib/spine_streamer_probe.wang` 内的手写
  Spine 4.3 JSON 字符串 + 自建骨骼/附件/关键帧数据。仓库里没有、也不 vendored 任何
  Spine 官方美术资源（`.json`/`.atlas`/`.png` 导出物）或运行时 SDK。
- 官方 Spine 美术与 runtime（C/C++/C# 专有 SDK）受版权保护，本机也不存在；
  本仓库「引擎代码 100% Wang」硬约束同样禁止把它们接进来。
- **[blocked] 真实资源接入**：官方示例工程、`.skel`/`.json` 导出、`atlas` 页纹理、
  官方 runtime 兼容认证全部不可做。不得把本 fixture 冒充官方资源或声称通过官方认证。
- **[blocked] 真 atlas 采样**：附件 UV 仍是确定性占位映射；没有图集页解析器。
- 本次只验证「用 2D 骨骼动画驱动表情/口型/挥手/待机并出图」这条能力链，
  不验证商业级美术质量。

## 实现要点

| 部件 | 做法 |
|---|---|
| `StreamerRig` | 显式 10 骨骼：`root/body/head/hairL/hairR/eyeL/eyeR/mouth/armL/armR`；9 附件区域（脸/眼/口/头发/身体/双臂）；加载后即解析出 bone index。 |
| `StreamerAnimator` | 纯 `(motion, tick) -> StreamerPose`。读取 spine43 已解析的 `Animation/Channel/Key`，在**整数 tick 域**（1000 tick/s）线性采样，按最大 key tick 取模循环；无墙钟、无随机、无 float 取模。 |
| 表情 | `neutral/blink/smile/talk/surprise` 五个状态。blink 周期 2400 tick 的前 120 tick 优先；talk 由 mouth scale 时间轴驱动；wave 前 300 tick 为 surprise，之后为 smile。 |
| 事件 | `blink/talk/wave` 三个 id，按 tick 窗口确定性生成，输出为 `pose.events` 队列；spine43 本身拒绝动画内 `events`，故在独立层实现。 |
| `StreamerRenderer` | 128×128 软件光栅：凸四边形扫描线填充；**三级 toon 色阶**（亮度乘数 74/100/116）；扩大 1.12 倍的深色描边；脸/头发/眼高光；背景 `(18,16,28)`，非黑。 |
| 出图 | `build/shots/spine-streamer-{idle,talk,wave}.png`，签名 `89504e470d0a1a0a`、8-bit RGB、128×128；双跑 `image.frame_hash` 一致。 |

### 为什么没有直接调用 spine43 的 `state_sample` / `render` / `world_matrix`

当前本机 debug 编译器的 AOT 后端缺少 `Math.Floor` / `Math.Abs` / `Math.Cos` /
`Math.Sin` / `List.Join` / `Fs.Exists` 等内建能力（已实测：`spine43.test.wang`
与 `core_math.test.wang` 在该编译器下同样报 `unsupported`）。为让本车道双端全绿：

- 角度三角函数用 16 项 Taylor 级数 + 整数减法减角，只依赖 `+ - * /`，双端逐位一致；
- 世界矩阵由本地 `StreamerAffine` 显式合成，不经过 `spine.world_matrix`；
- 动画采样改写为整数 tick 域，不经过 `spine.state_sample`（避免 `Math.Floor`）；
- PNG 写入用分块 hex 字符串 + `fs.write_bytes`，不经过 `image_io.save_png`
  （避免 `List.Join`）；PNG 校验直接读 `fs.read_bytes`，不经过 `vv.verify`（避免 `Fs.Exists`）。

`spine43.wang` 保持只读，未改动。它解析出的 `Skeleton/Animation/Channel/Key`
数据模型仍被本模块复用，所以「Spine 4.3 JSON 子集 + track/关键帧」语义不变。

### spine43 的能力边界（沿用其文档）

- 已支持：region 附件、bone translate/rotate/scale/shear、linear 关键帧、普通
  blend、软件三角形光栅。
- **[planned]**：mesh / weightedmesh 顶点与权重、IK / transform / path / physics
  约束、动画事件时间轴、drawOrder/attachment/slot 时间轴、贝塞尔曲线、add/multiply
  混合、真 atlas 页 UV。
- **[blocked]**：官方 runtime 兼容认证、官方示例资产验证。

## 公开 API（PascalCase）

`RigNew` / `RigFixtureText` / `RigBoneIndex` / `RigSummary` /
`StreamerConstants`（AOT 下跨模块读常量的唯一入口）/
`MotionName` / `ExpressionName` / `EventName` /
`AnimatorNew` / `AnimatorSample` / `AnimatorEvents` / `PoseEventIds` /
`RendererDraw` / `RendererFrame`。
数据类：`StreamerRig` / `StreamerAnimator` / `StreamerPose` / `StreamerEvent` /
`StreamerRenderStats`。常量 `Motion*`、`Expression*`、`Event*` 以模块级 `let` 提供，
跨模块请用 `StreamerConstants()` 的下标。

## 验证命令与证据

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\lib\spine_streamer_probe.wang
& $w test tests\spine_streamer.test.wang -j 1
& $w test tests\spine_streamer.test.wang -j 1 --native -v
```

`check`：`ok: 5 module(s), 153 function(s), 30 struct(s)`。

native AOT：`3 passed, 0 failed, 0 unsupported, 1 file(s)`。

- rig：`streamer: spine=4.3.35 bones=10 slots=9 skins=1 attachments=9 anims=3 draw_order=9 bones=10 slots=9 motions=3 expressions=5`
- pose：`idle(root_y=0.36 head_rot=0.4 expr=neutral events=)`；
  `blink(events=blink)`；`talk(mouth_scale_y=1.64 expr=talk events=talk)`；
  `surprise(expr=surprise)`；`wave(armR_rot=110.0 expr=smile events=wave)`
- 出图（128×128，双跑完全一致，解释器和 native 数字相同）：

| shot | quads | fill_px | outline_px | highlight_px | nonbg | frame_hash | png_bytes |
|---|---|---|---|---|---|---|---|
| idle | 9 | 5478 | 6892 | 311 | 4674 | -8358494708304088 | 49348 |
| talk | 9 | 5626 | 7077 | 304 | 4552 | -8201136641853754 | 49348 |
| wave | 9 | 5508 | 6853 | 332 | 4721 | 2950327905123973 | 49348 |

三帧 hash 两两不同；PNG 签名 / IHDR / 8-bit RGB / 尺寸均由 `fs.read_bytes` 直接校验。

解释器：`3 passed, 0 skipped, 0 failed, 3 total`。pose / 出图数字与 native 逐项相同
（`root_y=0.36 head_rot=0.4`、`mouth_scale_y=1.64`、`armR_rot=110.0`，三帧 hash 与上表一致）。
耗时证据：`animator_pose_and_events 1175 ms`、`rig_structure 1450 ms`、
`renderer_png_and_hash 540334 ms`（本机解释器约 0.33M ops/s，128×128 三帧双跑 + PNG 编码很慢；
native 同测试毫秒级）。

## 未验证

- 未跑全量套件（按任务要求只跑本车道单文件 + `check`）。
- 未接入真实 Spine 资源 / SDK / 官方认证（见 [blocked]）。