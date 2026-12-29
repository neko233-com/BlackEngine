# 补间、缓动与链式时间线

`src/animation/Tween.wang` 是引擎内置的补间模块，三层 API 共用同一套缓动曲线：

| 层 | 用途 | 池 | 分配 |
| --- | --- | --- | --- |
| `EaseValue` / `EaseValueAt` / `EaseValueInt` | 纯采样，无状态 | 无 | 零 |
| `Curve` / `CurveF64` | 单值补间，调用方持有 | 无 | 每次 new 一个 struct |
| `Chain` / `ChainNew` | 多段串行时间线 | 无 | 段落列表 |
| `TweenPool` + `Slot` | 成百上千并发补间 | 有 | 池内槽位复用 |

池化是可选的：只做 UI 弹跳、血条、镜头推进这类少量补间时用 `Curve` / `Chain`，不碰池，也不需要每帧回收。只有同一帧真的有几百个活补间，才建 `TweenPool` 走 `Slot`。

## 纯采样

```wang
const y = tw.EaseValue(tw.EASE_OUT_QUAD, 0.0, 100.0, 0.5); // 0..1 进度
const z = tw.EaseValueAt(tw.EASE_OUT_QUAD, 0.0, 100.0, elapsed, 0.4); // 绝对时间
const n = tw.EaseValueInt(tw.EASE_LINEAR, 0.0, 10.0, 0.5); // 四舍五入到整数
```

`t` 会被夹到 `[0, 1]`，未知缓动码退化为线性，`duration <= 0` 直接返回终点值。调用方不用预先校验。

## 链式单值：`Curve`

```wang
var fade = tw.CurveF64(0.0, 1.0, 0.35).Ease("out_quad").Delay(0.2).Loops(-1).PingPong(true);
fade.Tick(dt);
const alpha = fade.Value();
```

- 每个设置项都返回自身，整条设置可以写成一个表达式。
- `Tick(dt)` 返回 `true` 表示有限次播放已结束；`Done` 之后再 `Tick` 恒为 `true`，不重复触发。
- `Loops(-1)` 无限循环；`Loops(n)` 播 n 次；`PingPong(true)` 自动把一次性改成无限，因为没有回程可弹。
- `Seek(0..1)` 直接跳进度，`1.0` 视为播完；`Restart()` 回到起点并清计数。
- 取值用 `Value()` / `ValueInt()`，进度用 `Progress()`。

## 链式多段：`Chain`

```wang
var slide = tw.ChainNew()
    .Then(0.0, 100.0, 0.30, "out_quad")
    .Then(100.0, 60.0, 0.18, "in_out_sine")
    .Then(60.0, 60.0, 0.10, "linear");

slide.Tick(dt);
const x = slide.Value();
```

- 段与段之间自动衔接，跨段的时间溢出会带进下一段，掉帧不会吞段。
- `Then(from, to, duration, "ease_name")` 用名字；`ThenKind(..., tw.EASE_*)` 用常量，避免字符串查表。
- `Progress()` 按整条时间线总时长归一，不是当前段进度。
- `Loops(n)` / `Loops(-1)` 让整条时间线重播；`Restart()` 回到第一段。
- `SegCount()` / `SegIndex()` 供调试和事件触发用。
- 空链 `Tick` 一次即 `Done`，`Value()` 返回 0，不会越界。

## 池化：`TweenPool` + `Slot`

```wang
const pool = tw.TweenPoolNew(256);

const slot = tw.SlotOf(pool)
    .From(0.0).To(10.0)
    .Duration(0.5).Ease("out_cubic")
    .Delay(0.1).OnComplete(completeCase)
    .Play();

if slot.Ok() {
    // 池还有空位，补间已开始
}
tw.TweenUpdate(pool, dt);
const v = slot.Value();
```

- `SlotOf` 立即占槽，但任何参数在 `Play()` 时才提交，链式配置期间不污染池状态。
- 池满时 `SlotOf` 返回 `ok = false`，`Play()` 不抛异常，`Ok()` 为 `false`；不会静默占位。
- `TweenUpdate` 返回本帧完成的个数，完成事件按 `TweenEventAt` 顺序读，`TweenEventCurrent` 过滤陈旧代。
- `TweenRecycleDone` 回收已完成槽位；`Kill()` 立即归还；槽位 id 会被下一次 spawn 复用，所以跨帧持有 id 时 `TweenAlive` 必须校验。

底层自由函数（`TweenToF64`、`TweenToVec3`、`TweenSeek`、`TweenSetLoops`…）仍然公开，编辑器与工具链按需直接调用；`Slot` 只是它们之上的链式壳。

三维走 `VecSlot`，一条缓动同时插值 x/y/z：

```wang
const move = tw.VecSlotOf(pool)
    .From(bmath.V3(0.0, 0.0, 0.0))
    .To(bmath.V3(2.0, 0.0, -4.0))
    .Duration(0.4).Ease("out_cubic")
    .Play();
const pos = move.Value(); // bmath.Vec3
```

`VecSlot` 与 `Slot` 同壳同语义：池满 `Ok()` 为 `false`，`Kill()` 立即归还。

## 缓动表

`EaseCount()` 共 22 种，0 → 0、1 → 1，名字由 `EaseKind(name)` 解析：

`linear`、`in_quad`、`out_quad`、`in_out_quad`、`in_cubic`、`out_cubic`、`in_out_cubic`、`in_quart`、`out_quart`、`in_out_quart`、`in_sine`、`out_sine`、`in_out_sine`、`in_expo`、`out_expo`、`in_out_expo`、`in_circ`、`out_circ`、`in_out_circ`、`in_back`、`out_back`、`in_out_back`、`in_elastic`、`out_elastic`、`in_out_elastic`、`in_bounce`、`out_bounce`、`in_out_bounce`（`EASE_COUNT` 为准，别名不额外占号）。

## 验证

```powershell
build\toolchain\wang.exe test tests\Tween.test.wang
build\toolchain\wang.exe test tests\FluentTween.test.wang
```

`tests/Tween.test.wang` 覆盖池化自由函数（端点精确、delay、loop、seek、kill 复用、确定性）；`tests/FluentTween.test.wang` 覆盖 `Curve`、`Chain`、`Slot` 与纯采样函数（23 条）。