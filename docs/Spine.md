# Spine 4.3 动画模块

[Spine.wang](../src/lib/Spine.wang) 是 BlackEngine 内置的 Spine 游戏层模块，与 [Spine43.wang](spine43.md) 同层。公开 API 全部 PascalCase，字段沿用仓库 snake_case。底层是纯 Wang 的 `blackengine-spine43` 子集（非官方 Spine Runtime，不依赖 Unity / C# / 官方二进制）。

## 引入

引擎内直接按别名导入：

```wang
import Spine;
```

外部游戏工程通过 `wang.toml` 依赖，依赖 key 即导入名（Wang 支持大写标识符，已实测）：

```toml
[dependencies]
Spine = { path = "../BlackEngine/packages/spine" }
```

```wang
import Spine;

const asset = Spine.LoadAsset(json_text, atlas_text);
const player = Spine.NewPlayer(asset.skel);
Spine.Play(player, "walk", true);
Spine.Tick(player, 0.016);
Spine.Collect(player, asset.sheet);
const batch = Spine.Batch(player);
```

包清单 `packages/spine/wang.toml`：`name = "blackengine-spine"`，`version = "1.0.0"`，`entry = "../../src/lib/Spine.wang"`。GPU 蒙皮继续由 [SpineGpu.wang](spine-gpu.md) 负责，本模块不依赖窗口或 GPU。

## 功能

- **资源与校验**：`LoadAsset` / `LoadSkeleton` / `Validate` / `ReportText` / `InspectAtlas` / `AtlasReportText`，检查版本、缺失图集区域、越界、重叠、空皮肤、无动画等。
- **多轨播放**：8 轨，`Play*` / `PlayOnce*` / `PlayIfChanged*` / `TryPlay*` 全家桶，`Queue*` 每轨最多 8 个待播队列，空闲时入队立即播放。
- **事件**：START / COMPLETE / LOOP / INTERRUPT，容量 64，`ReadEvent` 逐个读取，`DropCount` 统计溢出；`PlayOn` 替换不同动画、`StopTrack` 停止活动轨都会推 INTERRUPT。
- **换装**：`SetAttachment` / `HideSlot` / `SlotAttachment` / `SlotColor` / `SetSlotColor` / `ResetSlotColor`；`SetSkins` / `ClearSkins` / `ActiveSkins` 通过重排 `skel.skins` 让活动皮肤优先；`SetSprite` / `SetSprites` / `ClearAttachmentOverride` / `ClearAllOverrides` 生成合成附件（`@sdk_sprite_N`）与覆盖皮肤（`@sdk_override`）。
- **挂点**：`CreateSocket` / `SocketPoint` / `SocketDirection`，跟随骨骼世界变换。
- **批次**：`CollectInto` / `Collect` / `Batch` / `NewBatch`，`SceneNew` / `SceneClear` / `SceneAppend` / `CollectIntoScene` 深拷贝四边形并做平移缩放合成，零缩放报错。
- **烘焙**：`Bake`（1..240 fps、最多 2048 帧、每骨 7 通道）/ `BakeFrameAt` / `BakeSample` / `NewBakedPlayer` / `SetBakedPlayerSpeed` / `SetBakedPlayerLoop` / `SetBakedPlayerPaused` / `BakedPlayerSeek` / `BakedPlayerTick`。
- **软件预览**：`RenderPreview` / `RenderPreviewBaked`，1..512 尺寸，基于 `spine43` 调色板图集与三角形哈希，用作像素回归。

## 播放语义

- `Tick` 仅推进时间并采样；`Playback` 返回当前轨状态（`active/name/loop/time/duration/progress/complete/queued`）。
- `SetTrackTime` 直接设置瞬时时间，不触发事件；`SetTrackLoop` 可在播放中切换循环；`SetTrackAlpha` 立即写回活动轨。
- 隐藏（`SetVisible(false)`）或暂停（`SetPaused(true)`）时 `Tick` 不推进。
- 单事件队列满 64 后丢弃新事件并累加 `DropCount`；一次循环跨越多个周期最多推 8 条 LOOP。

## 限制

与底层 `spine43` 一致：不支持事件时间线、slot 颜色/附件时间线、IK / transform / physics、deform、混叠合成、PMA、outline shader、UUID 特性、旋转或裁剪区域、多页图集。`SetSprite` 不校验图集 key，`Collect` 时才报 `missing atlas region`；`RenderPreview*` 仅绘制 region 附件，mesh 槽位跳过。`wang run` 加载含 animations 的骨架会触发上游解释器栈溢出（无动画骨架正常），用 `wang test` 验证。

## 验证

```powershell
$w = "build\toolchain\wang.exe"
& $w check src\lib\Spine.wang
& $w test tests\Spine.test.wang -j 1
```

结果：`check` 通过（5 模块 / 249 函数 / 42 struct）；`tests/Spine.test.wang` 解释器 14/14 通过。

Spine43 JSON 解析器不依赖 `bytes` / `AsBytes`，默认 `wang build`（native 目标，Windows Player 使用）可原生编译含 `Spine.wang` 的工程；开发期热更解释走 `wang run -w` / `wang build-lib`，Cranelift `--native` 测试分支目前仍受上游 `Math.Abs` 未实现限制。

独立发行镜像见 `neko233-com/BlackEngine-Spine-SDK`（public）；内置版本以本仓库 `src/lib/Spine.wang` 为准。