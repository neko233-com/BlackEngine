# Tween 时钟、池与数据验证

## 先用独立时钟

`src/animation/Tween.wang` 只接收调用方传入的秒数。默认的标量、向量、链和 Sequence 都不创建池。每个对象拥有自己的时钟，同一初态和输入顺序可重放。下面的代码可放进项目的 Wang 入口，调整相对路径后运行。

```wang
import "../src/animation/Tween.wang" as tw;
@Version("1")

fn main() {
    const c = tw.TweenF64(0.0, 100.0, 1.0).Ease("out_quad").PingPong(true).Loops(2);
    const uid = c.Uid();
    c.TickFrames(72, 60);
    const frame = c.Snapshot();
    Assert(frame.reverse && frame.played == 1);
    Assert(Math.Abs(frame.x - 96.0) < 1e-9);
    c.Pause();
    Assert(c.SeekTime(0.0));
    Assert(c.Value() == 0.0 && !c.IsPlaying());
    Assert(c.Kill(uid));
    Assert(!c.Kill(uid));
}
```

- `CurveF64` 与 `TweenF64` 同义。三维用 `CurveVec3(a,b,seconds)` 和 `.Vec3()`，传入和返回的向量都是独立值。想一次检查 x、y、z 和播放状态时用 `.Snapshot()`。
- `ChainNew().Then(a,b,seconds,"linear").ThenKind(b,c,seconds,kind)` 依次播放各段。绝对时间跨过多段时按累计时间二分定位。零宽度段在边界处跳过，有限播放的终点保持最后一段的终值。可用 `SegCount()`、`SegIndex()` 检查段号。
- 构造后自动播放。设置方法返回共享同一状态的拥有句柄，忽略返回值仍会修改该动画。通过方法访问状态，不依赖内部字段布局。配置、显式快照与向量读回可分配，普通 Tick 和标量查询没有逐帧新建对象。
- `Tick(dt)` 返回当前是否完成。`TickFrames(count,hz)` 以一次调用推进 `count/hz` 秒。检查中间事件时逐帧调用。非正步数、非正频率或非有限时间不推进。空链第一次 Tick 完成。全零时长到达延迟后只完成一次，包括无限循环配置。
- `Delay(seconds)` 只在首次或重播前扣除。负循环次数表示无限，零按一次。链式 `PingPong(true)` 在仅播一次时默认改为无限往返，指定有限次数请把 `Loops(n)` 放在其后。一次单程算一次播放。反向按同一曲线倒序采样，偶数次往返在起点结束。
- `SeekTime(seconds)` 包含初始延迟和整个循环时间，保留暂停状态，不发回调。负数和非有限参数返回 false。定位到有限终点后保持暂停。单曲线 `Seek(t01)` 跳过延迟，按归一化进度定位，1 表示有限动画的终点。`Restart()` 重置计数、方向和延迟并播放，已 Kill 的对象不能复活。
- `Progress()` 是当前一轮进度。`Elapsed()` 是本轮经过秒数，Chain 返回本轮整条链的已用时间。`PlaysDone()` 是累计次数，达到 int64 上限后饱和。`Snapshot()` 包括 UID、播放代、经过时间、时长、剩余延迟、进度、已播次数、方向、播放、完成、取消和数值字段。
- 纯函数 `EaseApply`、`EaseValue`、`EaseValueAt`、`EaseValueInt` 无需时钟。共 22 个缓动码，包括 linear 以及 quad、cubic、sine、expo、back、elastic、bounce 的 in、out、in_out 变体。未知名称按线性处理，预览工具会拒绝拼错的名称。

## 显式池及兼容迁移

```wang
const pool = tw.TweenPoolNew(256);
const handle = tw.SlotOf(pool).From(0.0).To(10.0).Duration(0.5).OnComplete(42).Play();
Assert(handle.Ok());
const uid = handle.Uid();
tw.TweenTickFrames(pool, 30, 60);
const event = tw.TweenEventAt(pool, 0);
Assert(tw.TweenEventValid(pool, event));
Assert(tw.TweenKillCurrent(pool, event.id, event.generation));
Assert(!tw.TweenKill(pool, uid));
```

- `TweenSpawn(pool)` 返回正 int64 UID。池满返回 -1。已有代码应删除硬编码的 0 和“下一次分配 ID 相同”的假设。所有查询和写操作传入完整返回值。只在调试时用 `TweenIndex(pool, uid)` 查槽位，失效时返回 -1。Slot 和 VecSlot 均在构造时申请槽位，Play 提交配置。手工池使用 `TweenToF64` 或 `TweenToVec3` 配合设置函数和 `TweenPlay`。
- `TweenUpdate(pool,dt)` 返回有完成通知的事件数，下一次调用清空事件缓冲。显式 `TweenRecycleDone` 回收结束的槽。读取 `TweenEventAt`、`TweenSnapshotOf`、`TweenVec3` 得到独立快照。`TweenSeek` 和 `TweenSeekNorm` 定位在本次单程，`TweenSeekTime` 用绝对时间。
- 重启保留实例 UID，变更播放代。延迟执行的单次播放回调可用 `TweenEventValid` 或 `TweenKillCurrent` 同时检查 UID 和播放代。不要用上帧的事件下标读新缓冲。
- UID 使用原子序号、运行时发号源和低 16 位槽索引。发号空间用尽显式失败。UID 只标识当前运行时内的实例，不跨进程、重载或独立嵌入上下文持久化，不计入回放哈希。JSON 请传十进制字符串。

## 多生产者取消

可变状态只由一个任务推进。每个池使用独立的有界 Channel，工作任务只持有通道和 UID。失败的 TrySend 不阻塞，调用者决定重试还是放弃。池的所有者按消息预算在帧边界消费，重复或陈旧的消息也消耗预算。过期 UID 无法访问下一位占用者。

```wang
const inbox: Channel<int64> = Channel.Create(128);
const accepted = tw.RequestKill(inbox, uid);
const killed = tw.DrainKills(pool, inbox, 64);
tw.TweenUpdate(pool, dt);
```

对独立曲线也可投递 UID，在单写者侧用 `curve.Kill(uid)` 比对。不得跨任务并行调用同一个可变池的 Update、Play 或 Kill。跨任务消息到达顺序由调用方记录，重放时复用该顺序和消费帧。

## 回归和预览

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test Tween FluentTween Sequence Preview TweenContract TweenConcurrency TweenPreview
pwsh -NoProfile -File ./tools/be.ps1 tween sample ease=out_quad loops=2 yoyo=1 ticks=72
pwsh -NoProfile -File ./tools/be.ps1 tween open lang=zh-CN
```

[原生编辑器预览](tween-preview.md)支持单步、暂停、拖动、PNG 和 JSON。性能比较用 Wang Release 原生编译 `benchmarks/TweenBench.wang`，分别记录池推进、独立推进和逐步读值，不把纯推进耗时当作渲染帧耗时。
