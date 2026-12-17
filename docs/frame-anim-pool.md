# 帧动画和对象池

帧动画池、整数池和图像池共用同一套槽位管理。调用方按需导入模块，自己持有池和载荷。

- `src/core/object_pool.wang` — `ObjectPool` 槽管理器 + `IntPool` / `ImagePool` 两个 SoA 具体包装
- `src/animation/frame_anim.wang` — `SpriteSheet` / `FrameAnimState` / `FramePool` + 渲染
- `tests/object_pool.test.wang`
- `tests/frame_anim.test.wang`
- `docs/frame-anim-pool.md`（本文件）

公共函数与常量 getter 全部 PascalCase；内部辅助保留 snake_case，字段名沿用仓库既有 snake_case（与 `tween.wang` / `particles/pool.wang` 一致）。未改 `docs/interface-lock.md` 中任何既有签名。

## 1. object_pool — 槽复用语义

`ObjectPool` 与数据解耦：id 是 `int64` 槽下标，载荷放在调用方并行 `List` 里（`IntPool.data` / `ImagePool.data` 是现成例子）。

- `ObjectPoolNew(capacity)`：`capacity < 1` 夹到 1；预分配 `free` / `active` / `used` 三条定长 `List`。`free` 初始化为 `[cap-1 … 0]`，首个 `ObjectAcquire` 返回 0。
- `ObjectAcquire(p)`：严格 **LIFO** 弹栈；满时返回 `-1`，`ObjectLastError` = `object pool: no free slots`，`ObjectLastCode` = `PoolErrFullCode()`。
- `ObjectRelease(p, id)`：越界 → `PoolErrRangeCode()` / `object pool: release id out of range`；重复释放或槽未激活 → `PoolErrDoubleCode()` / `object pool: double release or slot not active`。两种情况都返回 `false`，不改计数。
- `ObjectPeek(p)`：只读取下一次将发出的 id，满时 `-1`。
- `ObjectCompact(p)`：按 id **降序** 从 `active` 重建空闲栈，恢复规范状态（栈顶 = 最小空闲 id，与新建时一致）；无分配，返回空闲数。
- 统计 getter：`ObjectCapacity` / `ObjectFreeCount` / `ObjectUsed` / `ObjectAcquisitions` / `ObjectReleases` / `ObjectReuseCount` / `ObjectLastCode` / `ObjectLastError`；`ObjectIntegrity` 校验空闲栈无重复、无越界、无活跃 id（测试用，O(n²)，不在帧内调）。
- `reuse_count` 只统计"曾发放过的槽再次被发放"，首次发放不计。

零 GC：构造后不再 `push` / `List.New()`；acquire/release/compact/peek 只 `get`/`set`。零全局可变状态；无墙钟、无随机；同操作序列双跑完全一致。

### 跨帧回调和复用安全

同一槽位可以先后表示两枚子弹。第一枚子弹的延迟回调只凭槽号操作，会误删第二枚。取得槽位后立即调用 `ObjectSerial(p, id)`，把原池、槽号、序号一起保存。在池所属线程上执行回调，写入载荷前用 `ObjectIsCurrent(p, id, serial)` 校验。只需要回收时直接用 `ObjectReleaseCurrent(p, id, serial)`。回调到达时再读取序号会丢失保护。

```wang
let p = objpool.ObjectPoolNew(1);
let first = objpool.ObjectAcquire(p);
let serial = objpool.ObjectSerial(p, first);
objpool.ObjectRelease(p, first);
let second = objpool.ObjectAcquire(p);
AssertEq(objpool.ObjectReleaseCurrent(p, first, serial), false);
AssertEq(objpool.ObjectIsActive(p, second), true);
```

- 序号仅在原池实例内有效。热重载时若重建池，应取消旧回调，避免拿旧序号查询新池。并发访问需要调用方同步。
- `IntPool`、`ImagePool` 和 `FramePool` 从 `.slots` 取得同一套校验。同步代码仍可用原有槽号接口，按槽号释放不会检查序号。
- 调优时可读取 `ObjectPeakUsed` 观察同时占用峰值，`ObjectFullCount` 统计池满时的申请失败，`ObjectStaleCount` 统计因序号失效拒绝的释放。只读校验不累计失败。
- 运行 `pwsh -NoProfile -File ./tools/be.ps1 test tests/object_pool.test.wang tests/frame_anim.test.wang` 验证晚到回调、跨槽误用、压实和序号上限。

## 2. frame_anim — 帧推进与出图

- `FrameSheetNew(rects, durations, events, mode)`：`durations` 单位 **int64 毫秒**，每帧一个；`events` 是每帧整数事件 id（0 = 无事件），长度不符则视为全 0。`FrameSheetPlain` 是无事件版本。
  - 显式拒绝：0 帧 `frame animation: sheet needs at least one frame`；时长数不符 `frame animation: duration count must match frame count`；`duration <= 0` `frame animation: frame duration must be > 0`；坏模式 `frame animation: unknown play mode (expected loop/pingpong/clamp)`；非正矩形 `frame animation: frame rect must have positive size`。全部写入 `sheet.error`，`sheet.ok = false`。
- 模式：`ModeLoopCode()` 循环；`ModePingpongCode()` 两端翻向；`ModeClampCode()` 在当前方向终点停住（正向停末帧，倒放停首帧），置 `FrameFinished = true`，后续 update 不动。
- `FrameStateNew(sheet)` / `FrameUpdate(st, sheet, dt_ms)`：`update` 是 `(state, sheet, dt)` 纯步，无全局、无墙钟。部分 dt 正确累计（用 `need = duration - elapsed` 判定跨帧）；`dt <= 0` 空操作；步进守卫 1e6。
- 倒放：`FrameSetDir(st, -1)` + `FrameRestart(st, sheet)` 从末帧开始倒走。
- 帧事件：`FrameUpdate` 返回本次事件数；`FrameEventAt` / `FrameEventList`（预分配 scratch，前 `FrameEventCount` 项有效）/ `FrameEventsDropped`。事件是整数 id，**不依赖函数指针**。首次 update 会发出当前帧的入场事件。
- 出图：`FrameRender(img, sheet, st, x, y, alpha)` 从 `sheet.rects[current]` 取矩形，`rect.x/y` 决定纯色占位色、`rect.w/h` 决定大小，逐像素 `image.blend`；返回 blend 尝试次数（不等于可见像素数，alpha=0 时也计数）。`FrameRenderColor` 可指定 RGB。无效 sheet/state 返回 0，不画。
- `FramePool`（`FramePoolNew(capacity, event_cap)` → `FramePoolSpawn` / `FramePoolUpdate` / `FramePoolRelease`）：每槽一份预分配 `FrameAnimState`，槽 id 由 `ObjectPool` 发放/回收，双释放与越界同样被拒；一次 `FramePoolUpdate` 的事件拷进共享预分配 scratch，用 `FramePoolEventList` / `FramePoolEventAt` 读。`FramePoolStateAt` 可把槽状态交给 `FrameRender` 出图。

`[partial]` 出图目前是纯色占位纹理 + `image.blend`，没有真实 atlas 采样 / 纹理坐标；需要真纹理时应另接 `core/texture` 车道，本模块不假设像素来源。

## 3. AOT 注意（实际踩到）

`[blocked]` 原生 AOT 无法通过 import 别名访问另一模块的顶层 `let` 常量：报 `AOT cannot resolve variable '<alias>'`。绕过方式：为公开常量提供 PascalCase getter 函数（`PoolOkCode` / `PoolErrFullCode` / `PoolErrRangeCode` / `PoolErrDoubleCode`、`ModeLoopCode` / `ModePingpongCode` / `ModeClampCode` / `FrameErrNoneCode` / `FrameErrSheetCode`），测试与调用方只用 getter。模块内部直接使用自己的顶层 `let` 常量在 AOT 下正常。

## 4. 验证

在仓库根目录运行下列命令，覆盖对象池和帧动画的解释器与原生测试。构建和测试都由进程守护脚本管理。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test tests/object_pool.test.wang tests/frame_anim.test.wang
```

原有帧动画及复用用例的记录（2026-12-11）

- 对象池 churn：1000 次 acquire/release，`acq=1000 rel=1000 reuse=999`（LIFO 每次还同一槽），`free/active/used` 三条 List 长度始终 3；双跑快照 `snapshot_equal=true`。
- 拒绝：越界/双释放分别命中 `PoolErrRangeCode()` / `PoolErrDoubleCode()`，错误文本精确匹配。
- `compact`：4 槽中释放 0、2 后栈顶从 2 变为 0，`integrity=true`。
- 帧动画：clamp 三帧后 `finished=true loops=1 frame=2`；pingpong 6 次 100ms 得到 `dir: +1→-1→+1, loops=2`；倒放 `2→1→0→2`；事件序列 `[10]` / `[]` / `[30,10]`；双跑 trace `len=194 equal=true`。
- PNG：`build/shots/frameanim-0.png`、`-1.png`、`-2.png`，各 656 字节，签名 `89504e47`；每帧 48 次 blend，像素非黑，三帧 hash 互不相同；同帧重绘 hash 一致；解释器与 native 三次 hash 完全相同（7487032373295790 / 1581805767850885 / 6153324041295123）。
