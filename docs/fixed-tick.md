# BlackEngine — 固定 tick / 渲染解耦（fixed-tick）

状态：`[implemented]` — 解释器与 native AOT 双端实测通过，证据见文末。
实现文件：`src/render/FixedTick.wang`（纯 Wang，无 import，无顶层 `var`，无浮点）。
测试文件：`tests/FixedTick.test.wang`。
公开 API 全部 PascalCase；内置 key 使用新编译器 PascalCase 命名（`List.New`、`AssertEq`、`Io.Println` 等）。

## 1. 为什么存在

物理/服务端/回放/单机按固定 tick 推进；渲染跟随刷新率（60 / 120 / 144 / 240 Hz、可变、VSync 开关、降分辨率）。
两者之间只允许两样东西通过：**整数 tick 增量** 与 **定点 alpha**。可变帧 dt 永远不进 `Step`。

```
每渲染帧:
    dt = Present 给的帧间隔（MS_Q 单位）
    r = stepper.Advance(dt, tickMs)        // r.TickDelta, r.Alpha
    while r.TickDelta > 0:
        Step(world, 1)                     // dt_ticks = 1，纯函数，读不到墙钟
        r.TickDelta -= 1
    img = Render(interpState(alpha: r.Alpha)) // 只读，不回写 world
```

`Step(world, dt_ticks)` 与 `Render(alpha)` 严格分离：`Step` 收整数 tick；
`Render` 收 `[0, TICK_Q)` 的定点插值系数。`SnapshotInterpolator` 的输出是新的值对象，
禁止喂回物理世界；物理状态永远是唯一权威。

## 2. 时间单位（可复现的关键）

- `MsScale() = 720` 单位/毫秒，`MsPerSecond() = 720000`。
- 选 720 是为了让目标刷新率的帧间隔都是**精确整数**：
  60 Hz = 12000、120 Hz = 6000、144 Hz = 5000、240 Hz = 3000；60 Hz 物理 tick = 12000。
- `DtFromFps(fps) = 720000 / fps`。对 30/50/60/72/75/90/100/120/144/180/240 Hz 精确；
  其他频率截断，需要 bit-exact 回放时由调用方传入预计算精确值。
- `AlphaScale() = TICK_Q = 1000000`。alpha 是 `[0, TICK_Q)` 的定点数，表示当前 tick 到下一 tick 的进度。
- 所有运算整数；无浮点取模，无 `Math.Sqrt/sin/cos`（AOT 缺口）。

## 3. FixedStepper `[implemented]`

显式状态，全部在 `FixedStepper` 实例里，没有全局单例：

```
class FixedStepper {
    Accumulator: int64;  // 残余时间，MS_Q 单位，恒在 [0, TickMs)
    Tick: int64;         // 物理 tick
    AlphaQ: int64;       // [0, TICK_Q)
    TickMs: int64;       // 固定步长，dt_ticks = 1
    MaxSteps: int64;     // 单次 Advance 的追帧上限
    Dropped: int64;      // 被丢弃的 MS_Q 单位累计
    Overflows: int64;    // 触发上限的次数
}
```

- `StepperNew(tickMs, maxSteps) -> FixedStepper`
- `StepperValidate(s) -> string`（错误串为空表示合法）
- `s.Advance(dtSecondsMs, tickMs) -> StepResult`（等价 `StepperAdvance(s, dtSecondsMs, tickMs)`）
- `StepResult { Ok, Error, TickDelta, Alpha, Steps, Overflow }`：`Steps` 是 `TickDelta` 别名。
- `StepperHash(s) -> int64`、`HashStart()`：确定性摘要，用于双端/native 一致性验收。

`StepperAdvance` 与 `s.Advance` 每帧最多追 `MaxSteps` 步。仅当累计时间严格超过 `TickMs * MaxSteps` 时，超额时间计入 `Dropped`，`Overflows` 增加 1，返回 `Overflow=true` 并清零余数。恰好到达上限时不计丢帧。成功推进遵守 `Tick * TickMs + Accumulator + Dropped == 累计喂入 dt`，该等式按数学整数理解。

实时场景可显式选择 `StepperAdvanceLive(s, dtSecondsMs, tickMs)`。它同样限制完整步数，并把不足一步的余数留在 `Accumulator`。仅当可执行的完整步数大于上限时，才将多出的整步时间计入 `Dropped` 并报告 `Overflow`。超预算检测应同时检查 `Overflow || (Steps == MaxSteps && Accumulator > 0)`。两种入口都保留上面的时间守恒和错误回滚。回放继续使用既有 `StepperAdvance`。

在[夕照决斗](../examples/ChronoArena/FullBody.md)捕获的 69,984 µs 间隔，按零初始余量折算为 50,388 个 MS_Q 单位。每步 6,000，上限 8 步。实时入口执行 8 步，余 2,388，插值 398,000，随后喂入 3,612 可再走一步。固定回放入口仍将本次余量计入丢弃。运行 `pwsh -NoProfile -File ./tools/be.ps1 test FixedTick:Stepper` 复验。

为避免 int64 回绕，`Advance` 把帧时长拆成整步和余数，再与已有余数合并。按步数和余数判断是否超限，允许数学上的累计时间或追帧上限大于 int64 最大值。正常帧直接计算 `floor(Accumulator * 1000000 / TickMs)`。仅当乘积超出 int64 时，按整数阈值二分求得相同的向下取整结果，最多比较 20 次。

负帧时长、改变步长、非法配置或无法表示的新计数均返回 `Ok=false`，整份状态保持不变。计数超出 int64 时，`Error` 分别给出 `fixed_tick: tick counter overflow`、`fixed_tick: dropped time overflow` 或 `fixed_tick: overflow counter overflow`。失败时 `Steps`、`TickDelta` 和 `Alpha` 为零，`Overflow=false`。调用方应先检查 `Ok`。

## 4. SnapshotInterpolator `[implemented]`

`Snapshot` 全部定点字段：`XQ/YQ/ZQ`（位置）、`AngleQ`（2D 旋转）、
`RotXQ/RotYQ/RotZQ/RotWQ`（3D 四元数）、`Extra0Q/Extra1Q/Extra2Q`（自定义定点字段）。

- `SnapshotNew(id, tick, xQ, yQ, zQ, angleQ) -> Snapshot`（四元数默认单位）
- `SnapshotValidate(s) -> string`（字段绝对值上限 `1e12`）
- `InterpolatorNew(from, to, mode) -> Interpolator`（`from.Tick < to.Tick` 必检）
- `InterpolateSnap(it, alphaQ) -> InterpolatedState`（新的值对象）
- `InterpolatePair(from, to, mode, alphaQ) -> InterpolatedState`（逐次校验并读取当前端点）
- `LerpQ(a, b, alphaQ) -> int64`（原始整数插值，**不** clamp，供自定义字段用）
- `InterpHash(st) -> int64`

模式：
- `ModeClamp()`：alpha 夹到 `[0, Q]`，标准状态同步插值，不会越过最新快照。
- `ModeExtrapolate()`：alpha 夹到 `[-Q, 2Q]`，最多领先/落后一 tick，避免失控外推。
- 插值公式 `a + (b - a) * t / Q`，向零截断；解释器与 AOT 同结果。四元数按分量线性插值，
  渲染侧如需单位化自行处理；本模块不引入浮点。

**渲染专用，禁止回写模拟。** 两种插值都返回新对象，不修改端点。

### 迁移共享快照

`InterpolatorNew` 在构造时复制两个端点，校验失败时也保留当时的值。之后修改源快照不会改变 `it.From` 和 `it.To`。若渲染循环会复用并更新源快照，改用 `InterpolatePair` 直接读取最新值。它只在本次调用中借用端点，无需每帧重新构造插值器。

```wang
const a = ft.SnapshotNew(7, 10, 0, 0, 0, 0);
const b = ft.SnapshotNew(7, 11, 0, 0, 0, 0);
const pair = ft.InterpolatorNew(a, b, ft.ModeClamp());
a.XQ = 10;
b.XQ = 30;
const half = ft.AlphaScale() / 2;
const held = ft.InterpolateSnap(pair, half);                  // held.XQ == 0
const live = ft.InterpolatePair(a, b, ft.ModeClamp(), half);  // live.XQ == 20
```

## 5. DtPolicy `[implemented]`

`DtPolicy { Ok, Error, Kind, Name }`，名称来自 `PolicyTicks()/PolicySeconds()/PolicyAdaptive()` 或 `PolicyParse(name)`。

| 策略 | 允许用途 | dt 语义 |
|---|---|---|
| `dt_ticks` | physics / server / replay / single_player | 正整数 tick 数，直接进 `Step(world, dt_ticks)` |
| `dt_seconds` | animation / ui / narrative / tween / camera / script | 非负可变秒数派生量，不进 `Step` |
| `adaptive` | particles / cloth / fluid / soft_body | 正整数基础 tick，按误差切子步 |

- `PolicyGuard(policy, usage, dt) -> DtResult`：混用硬报错，不静默降级。
  例：`dt_seconds` 喂 physics → `"fixed_tick: variable dt_seconds fed to physics Step is forbidden"`；
  `dt_ticks` 喂 camera → `"fixed_tick: dt_ticks policy cannot drive camera"`。
- `AdaptiveSubsteps(policy, usage, dtTicksQ, errorQ, thresholdQ) -> AdaptiveResult`：
  `Substeps = clamp(ceil(errorQ/thresholdQ), 1, MaxSubsteps()=8)`，`StepTicksQ = dtTicksQ / Substeps`。
  误差由调用方按状态算出；不读墙钟、不读随机源。竞技同步/回放/服务端物理不得用 adaptive。

用途 id 与名字由 `UsePhysicsId()/UseServerId()/.../UseName(id)` 暴露，全是 PascalCase 公开函数。

## 6. 呈现配置 `[implemented]` / 真同步 `[planned]`

`PresentConfigNew(refreshHz, vsync, scalePercent, width, height) -> PresentConfig` 只做**记账**：
- `refreshHz` 支持 60/120/144/240；`0` 表示可变刷新（`FrameDtMsQ = 0`，每帧由调用方给 dt）。
- `Vsync` 是给宿主的提示位；`ScalePercent` 限 `[25, 100]`，`ScaledResolution` 整数缩放（640×360 @ 50% → 320×180）。
- 不支持的刷新率/缩放/分辨率返回 `Ok=false` 与明确错误串。

未做：
- 真 VSync / GPU 呈现同步 `[planned]`：本模块不调用任何 OS/GPU 同步 API，锁帧时由宿主按 `FrameDtMsQ` 喂帧。
- 可变刷新率的实际帧间隔采集 `[planned]`：宿主传入，模块内不读时钟。
- 与 `Step(world, dt_ticks)` 的物理世界类型直接耦合 `[planned]`：本车道只提供调度与插值；接入方在调用处组合。

## 7. 定向验证

从仓库根目录使用 pwsh 7.7+，可在测试路径后增加 `StepperInt64` 只运行六个边界用例。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$cases = @('test','tests/FixedTick.test.wang','--strict','-j','1','-v')
Invoke-BeProcess $w $cases 60
Invoke-BeProcess $w ($cases + '--native') 60
```

macOS 本机 release 编译器的单文件结果如下。此次仅验证 VM 和 native 行为。插值器成功与失败结果均保留输入快照的活引用，严格所有权检查的 `E_BORROW_ESCAPE` 仍单列。

- 修复前六个边界用例在 VM 和 native 各失败六项。修复后两端各通过 15 项，VM 跳过 0 项，native 不支持 0 项。
- 边界覆盖已有余数叠加最大帧时长、上限为 2^63 时恰好到达或超出两单位、极大步长下的 `499999 / 500000 / 999999` 插值精度，以及三种计数达到上限后拒绝溢出且仍可继续处理合法输入。
- 一秒 tick 数：60 Hz / 120 Hz / 144 Hz / 240 Hz = `60 / 60 / 60 / 60`（同一个 60 Hz 物理 tick）。
- alpha 区间：60 Hz `[0,0]`、120 Hz `[0,500000]`、144 Hz `[0,916666]`、240 Hz `[0,750000]`，均在 `[0, 1000000)`。
- 掉帧追赶：喂 1 秒大帧 + 1 个正常帧，`fed=732000 consumed=36000 dropped=696000 overflows=1`，守恒成立。
- 插值：`midX=1000000 midExtra=2000000 extrapolateX=4000000`。
- adaptive：`substeps=5 stepTicksQ=200000`，上限 `8`。
- 呈现：120 Hz / VSync on / 50% → `frameDt=6000 out=320x180`。
- 双跑 + 跨端钉死 hash：`trace_hash_run1=run2=1836825504`、`interpHash=729289364`。
