# Spine 模型导入与游戏控制

## 独立的 BlackEngine-Spine2D 库

[BlackEngine-Spine2D](https://github.com/neko233-com/BlackEngine-Spine2D) 独立维护解析、动画、约束、物理、裁剪、CPU 网格与 GPU 蒙皮数据，并拥有自己的测试和示例。独立项目只需 Wang，无需安装 BE。BE 负责工程文件访问、图集解码、图形设备与预览窗口。

源码开发首次运行 `../wang/target/release/wang run tools/be.wang -- prepare-spine`，或随 `prepare-gui` 一起准备依赖。根目录、editor 和 tests 的 Wang 锁文件指向同一提交。Full 组装时按 `tools/source/spine2d.lock` 核对每个文件，安装版使用本地路径。导入后，项目中的 `src/be/spine/Runtime.wang` 负责文件读取，`sdk/` 是固定的库副本。游戏构建不访问 GitHub。

## 纯 Wang 运行库与复杂约束

从 0.4.12 起，骨架解析、动画、约束、物理与网格裁剪都在 Wang 中执行。导入和播放无需安装 Spine、Node 或官方 Runtime，也不会加载 JavaScriptCore。每个 Rig 独立保存动画轨道、弹簧、表情、口型和几何缓冲。以下命令以 [Snowglobe](https://esotericsoftware.com/spine-examples) 的 shake 动作为例。

```sh
project='../MyGame'
./be spine import "$project" ../Art/snowglobe-pro.skel --name Globe --animation shake
./be spine inspect "$project" --details
./be spine render "$project" ./shake.png --sample 850 --physics on
./be spine render "$project" ./still.png --sample 850 --physics off
./be spine preview "$project"
```

默认使用 Wang。旧命令请移除 `--runtime official`。场景里旧的 runtime 值和模型目录中的脚本会被忽略。使用 `be spine select PROJECT NAME` 升级未修改的 0.4.11 或 0.4.12 游戏模块，原目录会备份在工程的 build 下。已手工修改的生成库不会被覆盖。若代码显式标注旧的 `spine.Player`，需要导入 `be/spine/sdk/src/Spine.wang` 并把类型改为 `spine2d.Rig`。

| 导出版本 | 仅用于测试的 spine-core | 本机验证 |
|---|---|---|
| 4.1.x | 4.1.56 | Mix-and-match，换装、表情和音量，4.1 不含物理约束 |
| 4.2.x | 4.2.121 | Snowglobe 的 47 条物理约束和五页图集，Tank 的路径、IK 和变换 |
| 4.3.x | 4.3.17 | 4.3.75-beta 的 Stretchyman、Celestial Circus、Spineboy，含 IK 目标、物理和动画事件 |

按导出顺序处理变换继承、单双骨 IK、变换映射、路径跟随、滑块与物理。弹簧使用各自的采样频率，按输入 tick 积累时间，支持平移、旋转、剪切和缩放。子骨先求解时保留它相对父骨的结果。`Update(0)` 只重新求姿态。`Seek` 跳转轨道时间并重置物理，不能凭时间恢复之前的外力历史。要重现物理，请重建实例并回放相同输入。启用物理的 `--sample` 从初态按 60 Hz 模拟到最近的整步，最大 10 分钟。

```wang
import "be/spine/Runtime.wang" as spine;
import "be/spine/sdk/src/Spine.wang" as spine2d;

pub fn Shake()->spine2d.Rig{
    let p=spine.LoadSelected();
    if(!p.ok){Panic(p.error);}
    Assert(p.Physics(true) && p.Play("shake",true) && p.Update(0));
    Assert(p.Mix("shake","idle",0.2));
    Assert(p.Queue(0,"idle",true,0.0));
    Assert(p.PhysicsTranslate(15.0,0.0));
    Assert(p.PhysicsRotate(0.0,0.0,5.0));
    return p;
}
```

- `Track(index,name,loop,weight)` 在 0 至 63 号轨道播放，空名称清除该轨。主动作使用轨道 0，表情使用 1。可对同一实例用 `Mix` 设置过渡、`Queue` 排队。每帧通过 `Events()` 取走事件，每次读取前最多保留 1024 条。声音由游戏自己播放。
- `Target(bone,x,y)` 在动画之后、约束之前设置局部坐标。用 `ReleaseTarget(bone)` 交回动画控制。Stretchyman 可用 `front-arm-ik-target`。
- `inspect` 的 `constraints` 和游戏的 `p.constraints` 列出每条约束的类型、名称和可调参数。按列表下标调用 `Constraint(index,"wind",0.8)` 或 `ReleaseConstraint(index,"wind")`。支持约束实际具有的混合权重、路径位置、间隔、阻尼、风力、重力等。下标从零开始，和求值顺序 order 分开。
- `ResetPhysics()` 重置惯性。角色销毁时调用 `Close()` 释放绘制缓冲。示例见 [工程测试](../tools/test-spine-official.wang.in)。
- [官方版本规则](https://esotericsoftware.com/spine-versioning) 要求运行库主、次版本与导出匹配。验证范围限表内版本和 BE 支持的 PNG 图集。未验证其他 beta 导出、非 Mac 宿主或所有 API 组合。BE 不提供编辑器创作能力。

逐帧验证在 [独立仓库的测试入口](https://github.com/neko233-com/BlackEngine-Spine2D/blob/main/tests/Verify.wang) 中执行。Apple Silicon Mac 首次运行 `../wang/target/release/wang run tests/Verify.wang -- --fetch --gpu --reference`，之后可移除 `--fetch`。只有测试目录的官方库对照程序使用 JavaScriptCore。BE 项目测试单独检查导入、口型、物理、GPU 读回与文件保护。

对照覆盖 30 组模型与导出版本的 JSON 和 SKEL，含循环和跨 180 度的动作过渡。334 次播放共 40,955 帧。按帧检查 11,845,788 个有效世界矩阵分量，位置误差上限为 0.005 个骨架单位，线性矩阵分量为 0.0001。另对 6 个 4.3 样本分别以两种格式检查 120 帧，验证裁剪后索引对应的 2,289,126 个顶点，坐标和 UV 容差为 0.001，同时检查页面、混合模式与三角形数量。此项未验证所有模型的逐像素一致性。

## 在 BE 工程中使用

直接运行 Full 根目录的 `be` 或 `be.exe`。模型的骨架文件（JSON 或 SKEL）、文本 ATLAS 和图集引用的 PNG 页需要同时存在。无需安装 Spine 编辑器。下面的名称来自 [Spine 官方 Mix-and-match 示例](https://esotericsoftware.com/spine-examples)，使用其他美术时先检查实际名称。

```sh
project='../MyGame'
art='../Art/mix-and-match'
./be spine import "$project" "$art/mix-and-match-pro.skel" --name Host --skin full-skins/girl --animation idle
./be spine import "$project" "$art/mix-and-match-pro.json" --atlas "$art/mix-and-match.atlas" --name Text
./be spine select "$project" Host --skin full-skins/girl --skin hair/blue --animation walk
./be spine inspect "$project" --details
```

也可以直接传 `spine import PROJECT hero.atlas --skeleton hero-ess.skel`。同一骨架同时有两种格式时，自动匹配优先选 SKEL。找到多个候选骨架时需用 `--skeleton` 指定。ATLAS 只描述图块和页，不包含骨骼动画。PNG 路径相对 ATLAS 所在目录。禁止读取越界引用和链接。

导入会先在隔离目录解析、检查区域并解码 PNG。通过后将原始骨架、图集和引用的图片放到 `assets/spine/Host/`，把纯 Wang 模块放到 `src/be/spine/`，并记录当前选择到 `spine.scene.json`。不同模型使用不同的 `--name`。相同内容不会重写。遇到同名但内容不同的文件会停止并保留原文件。导入和检查都不执行游戏代码。

## 游戏代码

从 `src/gameplay.wang` 导入模块。每个角色只加载一次，将 Rig 保存在自己的 Session 或组件字段里。不同实例的动画、换装、表情、口型和几何缓冲互相独立。

```wang
import "be/spine/Runtime.wang" as spine;
import "be/spine/sdk/src/Spine.wang" as spine2d;

pub fn CreateGuest()->spine2d.Rig {
    let guest=spine.LoadSelected();
    if(!guest.ok){Panic(guest.error);}
    Assert(guest.Play("walk",true));
    Assert(guest.Wear(["full-skins/girl","hair/blue"]));
    Assert(guest.Expression("blink",1.0));
    Assert(guest.BindMouth("mouth","mouth-close","mouth-smile"));
    Assert(guest.BindJaw("mouth",2.5));
    return guest;
}

pub fn FrameGuest(guest:spine2d.Rig,ticks:int64,rms:float64){
    Assert(guest.Voice(rms));
    Assert(guest.Update(ticks));
}
```

也可以用 `spine.Load("assets/spine/Text/model.json","assets/spine/Text/model.atlas")` 指定任意已导入模型。SKEL 的文件名为 `model.skel`。文件路径相对游戏根目录。已有数据可以用 `spine.Parse(bytesIn,"skel",atlasText)` 或 `spine.Parse(bytesIn,"json",atlasText)` 读取。

| 操作 | 接口 |
|---|---|
| 主动作 | `Play(name,loop)` 从头开始，`Stop()` 回到绑定姿态，`Seek(seconds)` 调整采样位置。|
| 换装 | `Skin(name)` 选整套皮肤，`Wear([base,hair,clothes])` 逐层叠加。靠后的同名附件优先，缺失时回退到 default。|
| 表情 | `Expression(name,weight)` 额外采样一条表情动画，传空名称清除。也可用 `Slot(slot,attachment)` 换眼睛、眉毛或嘴。空附件隐藏插槽，`Reset(slot)` 恢复动画控制。|
| 口型 | `BindJaw(bone,travel)` 控制下颌的纵向位移和缩放。`BindMouth(slot,closed,open)` 控制两张嘴部附件。二者可以单用或组合。需要原模型有相应绑定。|
| 直接设值 | `Mouth(0.0..1.0)` 持续到下一次输入或 `ReleaseMouth()`。手动 Slot 覆盖优先。|
| 音量驱动 | `Voice(rms)` 接受归一化均方根音量。`PCM16(block,offset,length,channels)` 接受小端单/双声道字节，每块最多 65536 字节。静音后平滑闭嘴，不打开麦克风。|
| 更新与绘制 | 更改参数后调用 `Update(ticks)`，每步 1/60 秒。用 `Update(0)` 刷新但不前进。读取 `surfaces` 前 `count` 项，按顺序提交。每项给出 `page`、`xyuv`、`indices`、`rgb`、`opacity` 和 `blend`。下一次更新复用这些缓冲。|

## CPU 和 GPU 蒙皮

导入、选择、预览、渲染和本地 arena 支持 `--skinning cpu` 与 `--skinning gpu`。导入或选择时设置会写入 `spine.scene.json` 的 `play.skinning`，预览和渲染时只覆盖当前会话。默认优先 GPU。

```sh
./be spine preview "$project" --skinning cpu
./be spine render "$project" ./gpu.png --sample 420 --skinning gpu
```

GPU 蒙皮不可用时使用 CPU。权重纹理超限、附件暂不兼容时，下一个兼容姿势仍可回到 GPU。着色器初始化或提交失败时，本次会话保持 CPU，提交失败的当前帧会清屏后按同一姿势重绘。查看报告中的 `requested`、`skinning`、`fallback` 可区分请求模式、实际模式和回退原因。CPU 模式负责在 CPU 上生成网格，原生窗口仍需要可用的基础 OpenGL 上下文。

## 外部服装与武器

装备图片可以独立于 Spine 工程。用 `--equipment FILE` 向 `spine preview`、`spine render` 或源码入口 `spine arena` 提供一次性的 JSON 数组。每张 PNG 的路径相对清单目录，允许多个裁片复用同一页。默认采用直通 Alpha。清单最大 64 KiB，1 至 256 项，最多 32 张 PNG，单张不超过 64 MiB，合计不超过 128 MiB。

```json
[
  {"file":"axe.png","group":"main","bone":"weapon","slot":"weapon","mode":"replace","pivotX":0.75,"pivotY":0.16,"rotation":-118,"width":165,"height":165},
  {"file":"shield.png","group":"left","bone":"hand1","slot":"hand1","mode":"after","width":90,"height":90,"x":12,"rotation":90}
]
```

`bone` 控制跟随的骨骼，`slot` 决定绘制层次。`before`、`after`、`replace` 分别表示画在插槽之前、之后、替换原图。默认 after。裁片 `left,top,w,h` 从图集左上角量起。骨骼局部坐标的 Y 轴向上，轴心从左下角起算，默认居中。支持 `x,y,width,height,rotation`（度）、`flipX,flipY`、`opacity`、RGB 整数 `color` 和 `blend`（0 普通、1 加法、2 正片叠底、3 滤色）。`pma:true` 表示源像素已预乘。参考 [Hero 示例清单](../tests/fixtures/ui/fluent/hero.json)，其他骨架请使用各自的骨骼与插槽名。

运行时在 `stage.Open` 之后注册纹理，装备更改后调用 `stage.Update(actor,0)`，保持当前动画时刻。整套更换可调用 `stage.Wear(actor,folder,spec)`，目录前缀应为空或以斜线结尾。更新失败可读取 `stage.skin.gear.error`。相同组的新装备替换旧件，卸下会露出原有动画附件。纹理缓存到 Stage 关闭。

```wang
let page=stage.LoadEquipment("assets/weapons/axe.png",false);
let axe=equipment.New("main","weapon","weapon","replace",page,256,256,0,0,256,256);
axe.width=165.0;axe.height=165.0;axe.rotation= -118.0;
axe.pivotX=0.75;axe.pivotY=0.16;
Assert(stage.Equip(actor,axe));
Assert(stage.Update(actor,0));
// 卸下时调用 stage.skin.gear.Remove("main")，或用 Clear() 卸下全部。
```

## GPU 实时蒙皮

BlackEngine 的 `SpineGL.Stage` 为每个角色保存独立的顶点缓冲、索引缓冲、权重纹理和姿态纹理。用 `stage.Update(actor,ticks)` 求解一次，再用 `stage.Draw(...)` 提交。更换角色前关闭原 Stage。骨骼、动画轨道、约束、物理、路径控制点和口型由 Wang 在 CPU 上求解，GPU 负责将所有可绘制网格、区域和裁剪轮廓的顶点变换到世界空间。遮罩轮廓使用独立的覆盖纹理，能跨图集页裁剪，包含指定的结束插槽。遮罩自身不参与取景。

- 每个顶点支持导入器允许的 1 至 256 个权重，保留符号和原始权重，逐影响应用网格变形。稳定布局只上传姿态数据。换装、附件更换、序列帧和绘制顺序变化才重建几何。全隐藏帧清屏并计入 `emptyFrames`，不会生成 CPU 网格。
- `gpuSkinned`、`cpuSkinned`、`maskPasses`、`layoutUploads`、`fallbacks` 分别记录 GPU 帧、CPU 帧、遮罩提交、几何上传和回退次数。资源上限仍然生效，包括每布局 500000 个影响、1050000 个索引、单个遮罩 2048 个顶点，以及设备纹理容量。几何或纹理预算触发的 CPU 回退只影响当前布局。
- 自定义宿主可使用 `runtime.Skinning("gpu")`，消费 `actor.gpu` 和 `skin.passes` 的前 `skin.used` 项。页号为负的命令将裁剪轮廓作为三角扇提交，其他命令使用索引三角形。不要同时调用两次更新。直接调用锁定 SDK 的 `actor.UpdateGpu` 仍受其 [原始数据约定](https://github.com/neko233-com/BlackEngine-Spine2D/blob/main/docs/GPU.md) 限制。

### GPU 回归验收

在源码仓库根目录执行。设备验收用编辑器锁定的 Wang Release 和真实 OpenGL 上下文，无法创建设备或检测到软件渲染器时失败。

```sh
../wang/target/release/wang run tools/be.wang -- test SpineSkinning SpineImport
../wang/target/release/wang run tools/be.wang -- spine verify-gpu
```

可追加多个 `--asset 骨架路径 图集路径`。路径相对仓库根目录，支持 JSON 和 SKEL，PNG 放在图集指定的位置。每个动画从开头、连续推进 9 tick、时长的 58% 和 87% 取样。只读模型数据，不执行项目脚本。默认使用内置的坐标渐变测试页，不依赖外部模型。结果位于 `build/shots/spine-gpu-*/report.json`，同目录保留重点帧的 PNG。

常规用例从解析和初始姿态完成后开始计数。任何一次 CPU 网格生成、设备回退、缺少 GPU 提交或遮罩漏画都会导致失败。测试复用实际上传的 GPU 缓冲，以 RGBA32F 逐顶点读回 XY 和 UV，最大绝对误差分别要求小于 0.002 和 0.00001。另用独立 CPU 蒙皮实例在同一相机下对比 1920 × 1080 预乘 RGBA。任一通道差值超过 2 的像素数不得超过双方有效像素并集的 0.1%。故障注入单独统计，验证提交失败时同一姿态重绘和下一帧继续播放。

## Mac 原生读回和左下角主播

```sh
./be spine preview "$project" --animation idle
./be spine render "$project" ./new.png --animation walk --sample 420 --expression blink --mouth 0.75

```

`preview` 中空格切动作，S 换皮肤，E 切换 blink 动画，M 切换嘴部开合。预览和读回的 `--sample` 单位是毫秒。用 `--slot eyes=eyes-closed` 指定附件，`--jaw BONE` 和 `--lips SLOT,CLOSED,OPEN` 指定口型绑定。可以在 import 或 select 时保存这些设置。render 和 preview 的覆盖不改变选择。

[Spine2D 示例](../examples/Spine2D/README.md) 仅在源码仓库运行。用 `../wang/target/release/wang run tools/be.wang -- spine arena examples/Spine2D` 启动。N 切动作，C 换装，E 眨眼，M 切换口型。

## 纯 Wang 模式的兼容范围和验证

- JSON 解析器支持 Spine 4.x 数组皮肤布局，SKEL 直接读取 4.1、4.2 和 4.3 的对应二进制布局。已对照 4.1.17、4.2.22 和 4.3.75-beta 的导出。其他版本和功能组合需要逐项确认。
- 支持 region、mesh、linked mesh、骨骼权重、稀疏变形、绘制顺序、插槽附件和透明度、线性、阶梯与贝塞尔插值。图集支持多页 PNG、裁边、0/90/180/270 度旋转和预乘透明度。当前 PNG 解码器要求非交错 RGB 或 RGBA，每页至多 4096 × 4096。
- 支持多轨混合、附件序列、文件夹内绘制顺序、双色着色、凸多边形反向遮罩和普通凹多边形裁剪。超出上限或无法识别的布局会返回错误。用 inspect 查看 warnings。反向凹遮罩、未测版本和所有混合组合不在验证范围内。
- [JSON 格式](https://esotericsoftware.com/spine-json-format)、[二进制格式](https://esotericsoftware.com/spine-binary-format) 与 [图集格式](https://esotericsoftware.com/spine-atlas-format) 可用于核对导出选项。真实素材验收使用 [固定版本的官方示例](https://github.com/EsotericSoftware/spine-runtimes/tree/0cc0803ea7003a51a1939b87262c8bedb4986494/examples/mix-and-match/export)，素材只在测试时使用。
- 源码仓库测试 `tools/test-spine-import.ps1 -FetchSample` 会检验输入摘要、工程代码、两种骨架采样、五种可区分的姿态和本地文件保护。已有同版本素材时改用 `-SampleRoot PATH` 指向该模型的 export 目录。

## 旧版 Spine 4.3 游戏模块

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

let asset = Spine.LoadAsset(json_text, atlas_text);
let player = Spine.NewPlayer(asset.skel);
Spine.Play(player, "walk", true);
Spine.Tick(player, 0.016);
Spine.Collect(player, asset.sheet);
let batch = Spine.Batch(player);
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

新项目使用 [BlackEngine-Spine2D](https://github.com/neko233-com/BlackEngine-Spine2D)。上面的 4.3 子集仍用于已有的编辑器和区域图集接口。
