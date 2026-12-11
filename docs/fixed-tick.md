# BlackEngine — 固定 tick / 渲染解耦（fixed-tick）

状态：`[implemented]` — 解释器与 native AOT 双端实测通过，证据见文末。
实现文件：`src/render/fixed_tick.wang`（纯 Wang，无 import，无顶层 `var`，无浮点）。
测试文件：`tests/fixed_tick.test.wang`。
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

**spiral of death 防护**：先算 `cap = TickMs * MaxSteps`。若 `Accumulator + dt > cap`，
把超出部分计入 `Dropped`、`Overflows += 1`、`Overflow = true`，累计量截到 `cap`。
因此卡顿时最多追 `MaxSteps` 步，剩余时间显式丢弃，不会无限追赶。
守恒式（测试断言）：`consumed * TickMs + Accumulator + Dropped == 累计喂入 dt`。

参数校验失败是 **no-op**：负帧 dt、改变 tickMs、非法配置都返回 `Ok=false`，状态不动。
`Advance` 是 `(state, dt)` 纯函数，双跑一致（见文末 hash）。

## 4. SnapshotInterpolator `[implemented]`

`Snapshot` 全部定点字段：`XQ/YQ/ZQ`（位置）、`AngleQ`（2D 旋转）、
`RotXQ/RotYQ/RotZQ/RotWQ`（3D 四元数）、`Extra0Q/Extra1Q/Extra2Q`（自定义定点字段）。

- `SnapshotNew(id, tick, xQ, yQ, zQ, angleQ) -> Snapshot`（四元数默认单位）
- `SnapshotValidate(s) -> string`（字段绝对值上限 `1e12`）
- `InterpolatorNew(from, to, mode) -> Interpolator`（`from.Tick < to.Tick` 必检）
- `InterpolateSnap(it, alphaQ) -> InterpolatedState`（新的值对象）
- `LerpQ(a, b, alphaQ) -> int64`（原始整数插值，**不** clamp，供自定义字段用）
- `InterpHash(st) -> int64`

模式：
- `ModeClamp()`：alpha 夹到 `[0, Q]`，标准状态同步插值，不会越过最新快照。
- `ModeExtrapolate()`：alpha 夹到 `[-Q, 2Q]`，最多领先/落后一 tick，避免失控外推。
- 插值公式 `a + (b - a) * t / Q`，向零截断；解释器与 AOT 同结果。四元数按分量线性插值，
  渲染侧如需单位化自行处理；本模块不引入浮点。

**渲染专用，禁止回写模拟**：`InterpolateSnap` 只读两个快照并产生新对象；不修改 `from`/`to`，不接触物理世界。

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

## 7. 验证（本机 debug wang 1.0.0，PascalCase builtin）

```
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check "src\render\fixed_tick.wang"
& $w test "tests\fixed_tick.test.wang" -j 1 -v
& $w test "tests\fixed_tick.test.wang" -j 1 -v --native
```

实测数字：
- `check`：`ok: 1 module(s), 55 function(s), 10 struct(s)`。
- 解释器：`7 passed, 0 skipped, 0 failed, 7 total`；native：`7 passed, 0 failed, 0 unsupported, 1 file(s)`。
- 一秒 tick 数：60 Hz / 120 Hz / 144 Hz / 240 Hz = `60 / 60 / 60 / 60`（同一个 60 Hz 物理 tick）。
- alpha 区间：60 Hz `[0,0]`、120 Hz `[0,500000]`、144 Hz `[0,916666]`、240 Hz `[0,750000]`，均在 `[0, 1000000)`。
- 掉帧追赶：喂 1 秒大帧 + 1 个正常帧，`fed=732000 consumed=36000 dropped=696000 overflows=1`，守恒成立。
- 插值：`midX=1000000 midExtra=2000000 extrapolateX=4000000`。
- adaptive：`substeps=5 stepTicksQ=200000`，上限 `8`。
- 呈现：120 Hz / VSync on / 50% → `frameDt=6000 out=320x180`。
- 双跑 + 跨端钉死 hash：`trace_hash_run1=run2=1836825504`、`interpHash=729289364`。