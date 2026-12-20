# UI 2D 验证：超长聊天 + RPG 战斗

新增文件仅三处：`src/ui/UiValidationProbe.wang`、`tests/UiValidation.test.wang`、本文档。
PNG 仅落 `build/shots/ui-validation-*.png`。其他源码（含 `VirtualList.wang` /
`Widgets.wang` / `Batch.wang` / `CanvasSystem.wang`）只读，未改动；无 git 写操作。

## 1. 状态

| 能力 | 状态 | 证据 |
|---|---|---|
| ChatProbe：10 万条确定性聊天 + 20 行驻留 | [implemented] | `wang test tests/UiValidation.test.wang -j 1` / `--native`，records=100000 resident=20 |
| RpgBattleProbe：Button/Image/List/VirtualList | [implemented] | 同上，hp/mp/turn/cooldown/hits 数字 |
| UiValidationProbe：双帧渲染 + 非黑 + 双跑 hash | [implemented] | 同上，双跑 hash 逐位相等；native 6/6、解释器 6/6 |
| PNG 落盘 + 签名校验（解释器） | [implemented] | `wang run src/ui/UiValidationProbe.wang`，两张 PNG 签名/IHDR 校验通过 |
| PNG 落盘（native AOT） | [implemented] | `ImageIo.SavePng` 改为平衡递归拼接（无 `List.Join`）；`tests/ImageIo.test.wang` VM 2/2、native 2/2，PNG 签名/可重复编码通过；`build/shots/image-io-aot.png` 656 B。PNG 回读解码见 `tests/PngLoad.test.wang`（VM 14/14、native 14/14，8-bit RGBA8 + RGB fallback） |
| 真网络聊天（真实消息源 / 连接） | [planned] | 本探针用显式 seed 的确定性生成器，未接网络 |
| 真 RPG 资源（真 sprite / 图集 / 音频） | [planned] | 头像与条用纯色 Image 代理，未加载外部资源；`ImageIo.LoadPng` 已可解码 8-bit RGBA8/RGB 等外部 PNG（`tests/PngLoad.test.wang` 14/14 双端），但本探针未接线外部资源加载 |
| 触摸手势：tap / long-press / drag / pinch 缩放 / 双指旋转 | [implemented] | `wang test tests/Gesture.test.wang --quiet` 15/15；`--native --quiet` 15/15，0 unsupported |
| 惯性（release 速度 / 橡皮筋回弹） | [implemented]（复用 ScrollView） | 由 `ScrollView.SvStep` 覆盖：释放保留速度、速度衰减与越界回弹；Gesture 状态机不重复实现惯性 |
| 与 UI 框架接线（CanvasSystem / 主入口 / 输入） | 未验证 | 由整合者完成；本车道不碰这些文件 |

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
- `PngVerify` 用 `fs.read_bytes` 读回真实字节，校验 PNG signature
  `89504e470d0a1a0a`、IHDR chunk 与 640×360 宽高字；非黑用 `NonBlack` 逐像素计数。
  这里只做签名/头检查：探针落盘的是 RGB type-2 帧，`ImageIo.LoadPng` 现可通过纯 Wang `PngDecode` 回退解码
  type 6，故探针未在落盘路径上解码像素。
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

## 6. 验证命令（未跑全量）

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w test tests\UiValidation.test.wang -j 1 --native -v   # 6 passed, 0 failed, 0 unsupported
& $w test tests\UiValidation.test.wang -j 1 -v            # 6 passed, 0 failed, 6 total
& $w run src/ui/UiValidationProbe.wang                    # 生成两张 PNG + 打印数字（本机解释器约 1344 s）
& $w test tests/Gesture.test.wang --quiet                  # 15 passed, 0 failed
& $w test tests/Gesture.test.wang --native --quiet          # native 15 passed, 0 failed, 0 unsupported
```

原生 6/6 与解释器 6/6 的公开数字（两端口径一致）：

```
chat records=100000 resident=20 pool=20 batches=1 geom=1 text=1 nonblack=3407 hash=-5783801485494447
chat end_error_px=0.0 first=99980 last=99999
double-run chat_hash=-5783801485494447 chat_hash2=-5783801485494447 battle_hash=-8014716733297975 battle_hash2=-8014716733297975
rpg hp=38 mp=24 turn=3 cooldown=3 hits=3 rejected=2
rpg party=4 loot=3 log_records=10000 log_resident=19 log_pool=19 batches=1 geom=1 text=1 nonblack=2219 hash=-8014716733297975
```

## 7. 边界与移交

- 本模块是**独立探针**，只证明 2D 控件与虚拟化在软件帧缓冲上的行为，
  不替换 UI 框架；接 CanvasSystem / 输入 / 主入口由整合者完成。
- 模拟状态显式传参、每帧 scratch 复用；无墙钟、无随机源、无顶层 `var`。
- 未验证项按契约写为 [planned] / 未验证，未把代理数据冒充真网络聊天或真 RPG 资源。
