# UI 2D 验证：超长聊天 + RPG 战斗

## 配装界面、场景交互和混合负载

`be unit CanvasDock CanvasGeometry CanvasHierarchy CanvasProject CanvasInspectorPanel` 检查四栏边界、坐标逆变换、目录筛选、组件编辑和引用定位。`be ui verify-designer` 在临时项目中构建一个 360×780 的背包预制体以及其中可复用的真实分支。设计器验收只运行英文界面，检查 `portrait-en.png`、`references-en.png`、`game-en.png` 和 `playback-en.png`。回放覆盖切换 Scene / Game、角色装备按钮命中、切换预制体并取消未保存的返回、通过面包屑返回父资源。

### 英文桌面输入验收

`be ui verify-input` 打开独立的 1280×760 英文窗口，使用临时项目，不会修改当前工程。验收程序只观察窗口输入和编辑结果。十分钟内完成以下操作，全程使用鼠标左键，macOS 的 Alt 对应 Option。

1. 在 Hierarchy 选中 CurrencyBar。可先拖动右下角改变大小，再点一次 Undo 恢复到 146×34。
2. 单击 Rect Transform 左侧的方块，打开 Anchor Presets。按下表顺序点击同一弹窗中的预设，行名与列名可用于单轴操作。

| 操作 | 锚点 | 轴心 | Pos X / Y |
|---|---|---|---|
| 单击 | Center / Top | 左上 | -162 / -32 |
| Shift + 单击 | Right / Bottom | 右下 | -196 / 714 |
| Alt + 单击 | Center / Middle | 右下 | 73 / -17 |
| Shift + Alt + 单击 | Right / Top | 右上 | 0 / 0 |

3. 按 Enter 关闭弹窗，点击 Save，再点 Reload。只有 UID 2、矩形、磁盘内容与重载结果全部吻合才算通过。输出目录保存 `input.jsonl`、`diagnostics.txt` 和每一步的英文 PNG。若按步骤调整过尺寸，还会有 `resize-en.png`。

### 设计稿与场景

执行 `be ui verify-psd`。在临时工程中，从带透明蒙版、多行与分段字体的 PSD 导入角色卡。通过画布设计器事务修改字体与锚点，再用 Agent 命令修改另一处锚点和按钮文案。检查过期的 revision 被拒绝，重新导入能保留 UID、手工控制和独立的事件配置。截断受管理的 PNG 后再次导入，检查会生成修复后的资源。程序在屏幕和透视场景中各绘制两帧并比较，点击 UID 41 的按钮都应得到 `party.recruit`。在输出目录检查 `psd-2d.png`、`psd-world.png` 和 `diagnostics.txt`。

用 `be build --entry tests/UiTypeShowcase.wang --out build/rich-label-proof` 构建并运行 `build/rich-label-proof/blackengine`，检查 `build/shots/ui-type-screen.png` 和 `build/shots/ui-type-world.png` 中的字形分段、描边、投影和切换后的进度。

在根目录用 `be build --entry tests/UiShowcase.wang --out build/ui-showcase` 构建并运行 `build/ui-showcase/blackengine`。检查 `build/shots/ui-loadout.png` 和 `build/shots/ui-world-loadout.png`，两张均为 1920×1080。角色和图标使用仓库已记录授权的现有素材。示例实际切换选中项、渲染 3D 提灯并检查投影命中。

- `be test UiDocument CollectionView LayoutGroup Navigation Sprite2D UiStress PsdReader PsdCanvas` 覆盖绑定、翻译、缩放、滚动复用、模态输入、拾取、混合帧重放和分层导入。
- `be unit CanvasDraft CanvasGeometry Browser WorkspaceState` 验证手工操作与 JSON 编辑共用同一套坐标、UID、分支、显隐与历史记录。
- `be unit CanvasObjects CanvasAnchors CanvasHierarchy` 验证创建按钮分支、树形折叠、16 个预设和 8 个单轴入口、Shift 和 Alt 组合、跨父级移动，以及 Inspector 与 Agent 数值往返。
- `be ui verify-designer` 在临时工程内通过编辑器命中区域执行点击和文本事件，检查层级菜单、锚点、英文改名、字体样式、撤销、保存与重载。对照 `anchor-en.png`、`anchor-align-en.png`、`anchor-stretch-en.png`、`position-fixed-en.png` 和 `position-stretch-en.png`，检查弹窗与 Inspector 中的 Pos X、Pos Y、Pos Z。窄窗口也要能切换播放速度和关闭弹窗。它还在相同的拖动目标判定及提交函数内验证改父级和保存为预制体，检查重新插入、单根保护与自动保存。需要本地桌面 GL 上下文，输出 1080p PNG 和渲染诊断。此测试注入已提交文本、修饰键状态和指针坐标，不覆盖系统输入法候选窗口或操作系统的原始鼠标捕获。
- `be ui verify-mixed` 和 `be spine verify-gpu` 独立记录原生 GPU 数据。UiStress 的静止帧检查只统计绘制准备与缓存复用。实际帧耗时应查原生报告的 benchmarks。

默认视觉验收输出两套 1920 × 1080 图。欧美卡通聊天界面和二次元战斗界面使用[现成 CC0 美术资源](../tests/fixtures/ui/README.md)及 OFL 字体。小尺寸逻辑测试保留位图字形回归，以便独立检查虚拟列表、事件、批次和可重放性。

## 1. 状态

| 能力 | 状态 | 证据 |
|---|---|---|
| ChatProbe：10 万条确定性聊天 + 20 行驻留 | [implemented] | `wang test tests/UiValidation.test.wang -j 1` / `--native`，records=100000 resident=20 |
| RpgBattleProbe：Button/Image/List/VirtualList | [implemented] | 同上，hp/mp/turn/cooldown/hits 数字 |
| UiValidationProbe：双帧渲染 + 非黑 + 双跑 hash | [implemented] | 同上，双跑 hash 逐位相等；native 6/6、解释器 6/6 |
| 图片输出 | 已实现 | 原生执行检查 PNG 签名和尺寸，见第 6 节 |
| 真网络聊天（真实消息源 / 连接） | [planned] | 本探针用显式 seed 的确定性生成器，未接网络 |
| 角色和装备 | 已实现 | ValidationGallery 通过 CanvasSystem 合成 RGBA 插画、血条和 glTF 提灯 |
| 触摸手势：tap / long-press / drag / pinch 缩放 / 双指旋转 | [implemented] | `wang test tests/Gesture.test.wang --quiet` 15/15；`--native --quiet` 15/15，0 unsupported |
| 惯性（release 速度 / 橡皮筋回弹） | [implemented]（复用 ScrollView） | 由 `ScrollView.SvStep` 覆盖：释放保留速度、速度衰减与越界回弹；Gesture 状态机不重复实现惯性 |
| 输入 | 部分覆盖 | 功能测试使用模拟点击，验收图只检查渲染 |

## 2. 公开 API（PascalCase）

```wang
// Chat
ChatSource / ChatScene / ChatStats
ChatNew(seed, count, scale) / ChatStep(scene)
ChatScrollToIndex(scene, i, align) -> bool   // 越界显式 false
ChatScrollToEnd(scene) -> float64            // 末尾落点误差 px
ChatRender(scene, img, batch) -> ChatStats
ChatLabelAt(src, i) -> string                // 越界返回 ""

// RPG
UiButton / UiImage / RpgLogSource / RpgState / RpgScene / RpgStats
RpgNew(seed, log_count, scale) / RpgAction(scene, id) -> bool
RpgClick(scene, x, y) -> int64               // -1 未命中 / -2 命中但拒绝 / >=0 按钮 id
RpgTick(scene) / RpgLogStep(scene) / RpgScript(scene)
RpgRender(scene, img, batch) -> RpgStats
RpgLogLabelAt(src, i) -> string

// Validation
ValidationFrame / ValidationReport
UiValidationFrame(seed, chat_count, log_count, scale) -> ValidationFrame
UiValidationHashes(seed, chat_count, log_count, scale) -> ValidationReport  // 纯内存，双端
UiValidationDump(seed, chat_count, log_count, w, h) -> ValidationReport    // 解释器落盘
PngVerify(path, w, h) -> bool / NonBlack(img, r, g, b) -> int64

// Gesture（src/ui/Gesture.wang，确定性状态机：时间/坐标全部调用方注入，不读墙钟）
Gesture / GestureEvent
GestureNew(tap_slop, long_press_sec, drag_slop) -> Gesture
GestureBegin(g, id, x, y, t) -> GestureEvent   // 指针按下
GestureMove(g, id, x, y, t) -> GestureEvent
GestureEnd(g, id, x, y, t) -> GestureEvent     // 指针抬起
GestureStep(g, t) -> GestureEvent              // 轮询长按阈值
GestureCancel(g) / GestureCount(g) -> int32 / GesturePhase(g) -> string
// Event.kind: tap | long_press | drag | pinch | none
// drag: tx/ty 相对按下点累计位移，dx/dy 相对上一事件增量
// pinch: scale = 当前双指距离 / 基线距离；rotation = 当前夹角 - 基线夹角（rad，[-pi, pi]）
```

## 3. ChatProbe

- 10 万条消息由 `seed=20261211` + 索引经小 LCG 混合得到，**无墙钟、无随机全局**；
  `VirtualSource.count()` 返回 100000，`label(i)` 只在行进入可见区时按需生成。
- 640×360：view=`(0,24,640,336)`，fixed_h=15px，spacing=2px → 每帧仅
  **20 行驻留**（pool=20），不构造 10 万个控件。
- 一帧 solid + glyph 全走 atlas=-1 的同一个 BatchBuilder → **batches=1**
  （geom=1 / text=1）。
- `ChatScrollToEnd` 把最后一行锚到视口底，实测 **end_error_px=0.0**，
  first=99980 / last=99999。
- 越界：`ChatScrollToIndex(-1)`、`ChatScrollToIndex(count)` 返回 false 且不改状态；
  `ChatLabelAt` 越界返回空串。

测试帧（0.125 缩放 = 80×45，仅为解释器提速）实测：
`records=100000 resident=20 pool=20 batches=1 geom=1 text=1 nonblack=3407 hash=-5783801485494447`。

## 4. RpgBattleProbe

| 部件 | 实现 | 固定数值证据 |
|---|---|---|
| Button | ATK(0) / SKILL(1) / GUARD(2)，`event.dispatch` 点击命中 | 中心点击返回 id；端点外返回 -1 |
| Image | 头像 + HP/MP 轨道 + 两帧复用的填充矩形 | 填充宽度随 hp/mp 变 |
| List | 队伍 4 人 + 掉落 3 件（`List<string>`） | party=4 / loot=3 |
| VirtualList | 战斗日志 10000 条，可见窗口实例化 | resident=19 / pool=19（≤25） |
| 批次 | 全部同批 | batches=1 / geom=1 / text=1 |

脚本序列 `RpgScript`：ATK → SKILL → tick×3 → SKILL。定点变化：
ATK `hp-12, mp+4`；SKILL `hp-25, mp-10, cooldown=3`；
终态 `hp=38 mp=24 turn=3 cooldown=3 hits=3 rejected=0`（脚本内）。
显式测试还验证：冷却中再次 SKILL 被拒（hp/turn 不变，rejected+1）、
tick×3 后冷却归零可再次释放、未知 id 与未命中均被拒。

80×45 测试帧：`nonblack=2219 hash=-8014716733297975`，双跑 hash 一致。

## 5. UiValidationProbe

- 每张场景渲染到独立 `image.Image`，`BatchBuilder` 跨场景/跨帧复用；
  无顶层可变全局，状态全在显式 scene/state 对象里。
- PNG：`build/shots/ui-validation-chat.png`、`build/shots/ui-validation-battle.png`。
- `PngVerify` 校验 PNG 签名及指定宽高。下述批次、非黑像素和哈希统计针对逻辑探针。视觉验收图另行合成，聊天内容使用示例文案，战斗界面读取同一次探针的生命、法力和回合数。
- 双跑 hash：同一 seed/记录数/scale 两次独立构建的帧指纹逐位相等。
  指纹是**8× 降采样**后的 `image.frame_hash`（640×360 → 80×45 采样网格），
  目的是让解释器预算可控：整幅 `frame_hash` 每字节约 32 步算术，实测单帧超过 2 分钟。

640×360 探针实跑（seed=20261211，100000 聊天 / 10000 日志）：

```
chat: records=100000 resident=20 pool=20 batches=1 geom=1 text=1 nonblack=206080 hash=1077248955703819 hash2=1077248955703819 stable=true
chat: end_error_px=0.0 end_ok=PASS png_sig=true verdict=PASS
rpg : hp=38 mp=24 turn=3 cooldown=3 hits=3 rejected=0
rpg : party=4 loot=3 log_records=10000 log_resident=19 batches=1 geom=1 text=1 nonblack=121576 hash=7912318059199747 hash2=7912318059199747 stable=true
rpg : png_sig=true verdict=PASS
```

两张 PNG 均 691678 B，签名与 640×360 IHDR 校验通过，肉眼非黑（聊天末尾 20 行 / 战斗栏与按钮）。

## 5b. Gesture 触摸手势状态机

- 纯确定性：`t`（单调时钟，秒）与坐标全部由调用方经 Begin / Move / End / Step 注入；
  不读墙钟、无随机源、无顶层 `var`。
- 相位：idle（无指针）→ single（单指）→ two（双指）；第三指按下被忽略。
- 手势判定：
  - tap：抬起时位移在 slop 内且时长未达长按阈值；
  - long_press：`GestureStep` 轮询，时长 ≥ 阈值且位移 ≤ slop，只触发一次；触发后再移动按 drag 上报；
  - drag：位移越过 slop，`tx/ty` 为相对按下点累计位移，`dx/dy` 为相邻事件增量；
  - pinch：双指 `scale = 当前距离 / 基线距离`，`rotation = 当前夹角 - 基线夹角`（rad，包裹到 [-pi, pi]），
    另附质心相对基线位移 `tx/ty`。
- 多指顺序：第二指进入 two 相位；抬起后回到 single。曾进入 two 的手势，剩余手指抬起不再
  产生 tap；`GestureCancel` 清空全部捕获回到 idle。
- 惯性不在此重复实现：pan / scroll 目标的释放速度、衰减与橡皮筋回弹由
  `ScrollView.SvStep` 覆盖。

测试覆盖（`tests/Gesture.test.wang`，15 例）：tap 与 slop 边界内 / 外、长按阈值边界
（0.499 s 不触发、0.5 s 触发一次）、长按被移动取消、长按后转 drag、drag 累计 / 增量、
pinch 缩放 ×2、旋转 45°、质心平移、双指抬起不 tap、第三指忽略、cancel 复位、
双跑确定性（kind / id / 位移 / scale / rotation 逐位一致）。

## 6. 验证命令

```sh
wang run tools/be.wang -- test UiValidation ModelView CanvasAsset OrthographicSprite
wang run tools/be.wang -- build --entry src/ui/UiValidationProbe.wang --out build/ui-gallery
build/ui-gallery/blackengine
```

## 7. 世界空间精灵遮罩

准备正交或透视相机后，调用 `bb.BeginMasks(view,firstOrder,lastOrder)`，用 `bb.SpriteMask(view,img,shape)` 叠加一个或多个精灵的 Alpha 轮廓。遮罩沿用精灵自己的世界变换、翻转和 cutoff，不写颜色或深度。消费精灵通过 `interaction` 选择 `inside`、`outside` 或 `none`，通过 `order` 选择排序范围。调用 `bb.EndMasks(view)` 结束当前范围。重新准备相机会清除之前的遮罩状态。

## 混合画布与负载验收

```sh
wang run tools/be.wang -- test CanvasCache CanvasStress SpineEquipment SpineStability
wang run tools/be.wang -- ui verify-mixed
```

使用与编辑器锁文件一致的 Wang Release。原生验收需可用的桌面 OpenGL 上下文。结果写入新建的 `build/shots/ui-mixed-*/` 目录，包括 `party.png` 和 `report.json`。角色使用现成插画组成的测试骨架，真实导出骨架另由 [Spine GPU 验收](Spine.md#gpu-回归验收) 覆盖。

1. 设置粒子混合（无、普通、加法、两者）、角色数（0、1、3）、3D 模型开关、密集层开关、矩形裁剪开关、两种皮肤顺序、三套外部装备和 Spine 裁剪开关。共 1152 种组合。
2. 每组连续两次绘制同一 tick，逐字节比较整帧 RGBA，对照预期粒子数、前景标记和可见角色数，验证几何、姿态和贴图无需重复上传。切到重负载再切回时应恢复同一画面。
3. 分四档测量，每档预热 12 帧，再统计 120 帧。每帧推进一个固定 tick，记录从更新到 GL 完成的微秒数，包含同步等待，不含窗口呈现、屏幕刷新和 PNG 编码。记录 P50、P95、P99、最大耗时和超过 16667 微秒的帧数。
4. 运行时每个 `SpineView` 通过 `BindSpine` 获取独立的离屏纹理，动画和粒子由调用方按固定 tick 推进。合成时沿用 CanvasSystem 的层级、遮罩与批次顺序。已关闭、未绑定或读写同一目标的纹理会导致提交失败。
