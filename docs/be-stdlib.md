# BlackEngine 官方库门面 `be_stdlib`

一个 import 拿到引擎高频能力。纯 Wang，无 host FFI，无顶层 `var`，AOT 安全。

```wang
import "../src/lib/BeStdlib.wang" as be;   // 路径按当前文件目录解析

@version("1")                                // 必须在所有 import 之后

fn step(state: State, dt: float64) {
    be.MathClamp(dt, 0.0, 0.1);
    let next = be.RngInt(state.rng, 0, 10);  // rng 是显式状态，不读墙钟
    be.CollSortI64(state.scratch_i64);       // 复用调用方缓冲，帧内零新建大对象
}
```

文件：`src/lib/BeStdlib.wang`（实现）、`tests/BeStdlib.test.wang`（12 用例）、本文（边界与证据）。

## 1. 能力面

`check` 实测：`ok: 3 module(s), 153 function(s), 11 struct(s)`。

| 组 | 代表 API | 来源 |
|---|---|---|
| 数学 | `MathV3*` / `MathMat4*` / `MathClamp` / `MathLerp` / `MathRad` / `MathSaturate` / `MathSmoothstep` / `MathIClamp` / `MathIAbs` / `MathIMin` / `MathIMax` | **包装** `src/core/Bmath.wang`（签名冻结于 `docs/interface-lock.md §4.1`）+ `math.*` 内建；`Smoothstep`/`Saturate` 为新建 |
| 集合 | `CollSortI64` / `CollSortString` / `CollUniqueSortedI64` / `CollMapKeysSortedI64` / `CollMapKeysSortedString` / `CollScaleI64` / `CollClampF64` / `CollMapI64ToString` / `CollCountAboveI64` | **新建**。Wang 内建只有 `List.where/map`，没有稳定排序/去重；这里用插入排序 + 显式 `out` scratch |
| 格式化 | `FmtI64` / `FmtHexI64` / `FmtFixed` / `FmtFloat` / `FmtPadLeft` / `FmtVec3` | **新建**。无内建格式化；`FmtFixed` 用整数定点渲染，避开 `ToString(float64)` 的后端差异（解释器给 `1.0`，native 给 `1`） |
| 序列化 | `SerObject` / `SerArray` / `SerPut*` / `SerPush*` / `SerParse` / `SerDump` / `SerGet*` / `SerLen` / `SerKeys` / `SerToJson` / `SerFromJson` | **新建** YAML 子集读写器 + **包装** `json.*` 值构造/取值。内建 `yaml.*` 未作为主路径（见 §3） |
| 确定性随机 | `RngNew` / `RngNext` / `RngNextFast` / `RngInt` / `RngFloat` | **新建**。xorshift32（算术移位 + `core/Png.wang` 的 `xor32`）与 Park-Miller LCG，状态显式传入 |
| 固定时钟 | `ClockNew` / `ClockNow` / `ClockAdvance` / `ClockNext` | **新建**。只读写注入的 `Clock.t`，不调用 `Time.NowMs` / `os.*` |
| 日志 | `LogTrace/Debug/Info/Warn/Error` / `LogSetAppender` / `LogSetFormat` / `LogSetClock` | **包装** `log.*`。Wang 无用户变参函数，故 `{}` 占位用转义字面 `be \{\}` 包装单字符串消息 |
| 路径与 ID | `PathJoin` / `PathBase` / `PathExt` / `IdNew` / `IdNext` | **新建**。纯字符串处理 + 显式 `IdGen.counter` |
| 基准 | `BenchMathOps` / `BenchRngOps` | **新建**。确定性 checksum，测试打印操作数 |

## 2. 设计约束如何落地

- **零全局可变状态**：文件内只有 `let BE_SLASH` / `BE_BACKSLASH` / `BE_PAD_SPACES`（不可变字符串常量）。没有任何顶层 `var`，没有懒加载全局表。AOT 下 `let` 持有的可变对象不跨调用持久，因此 RNG/时钟/ID 全部用 `class` 实例显式传参。
- **帧内零分配**：`Coll*` / `Fmt*` / `Rng*` / `Clock*` / `Id*` 不新建容器；批量函数签名带 `out: List<T>`，先 `out.Clear()` 再复用。`SerDump` 会为键排序新建 scratch `List<string>`——序列化是离线/配置路径，不是每帧路径。
- **确定性**：所有操作是 `(state, dt)` 式纯函数或对调用方状态对象的显式修改；没有墙钟、没有 `random.*` / `Math.Random`、没有 `uuid.*`。排序稳定，对象键显式排序，`FmtFixed` 定点渲染。
- **后端显式报错/适配**：不使用任何 native 不支持的内建（见 §4），测试解释器 + native 双绿。

## 3. YAML 优先、JSON 仅互操作

**格式选择**：场景/配置/存档走 `SerDump` / `SerParse`（YAML 1.2 子集，缩进映射 + `- ` 序列 + 标量为 int/float/bool/null/单引号或双引号字符串 + 行首 `#` 注释）。JSON 只在 `SerToJson` / `SerFromJson`（wire/工具 schema）出现。理由：

1. 内建 `json.*` 值对象键序在不同后端不一致（解释器排序、native 保留插入序），`SerDump` 显式 `CollSortString(keys)` 后两后端逐字节一致。
2. 内建 `Yaml.Stringify` 在 native AOT 直接 unsupported；内建 `Yaml.Parse` 在 native AOT 对多位整数/浮点产生损坏的 json（`a: 12` 再 `Json.Stringify` 触发 `0xc0000005`；`a: 1.5` 读回 `0`）。所以读写入口全部自实现，可验证两后端一致。
3. YAML 是人工可编辑格式，`SerDump` 输出稳定、可 diff。

**性能真值**（本机 debug 构建的实测，非墙钟断言；benchmark 程序放在临时目录，不在仓库）：

| 操作 | 解释器 | native AOT | 命令/口径 |
|---|---|---|---|
| `BenchMathOps` 迭代 | 200,000 / 785,543 µs ≈ **255k it/s** | 2,000,000 / 129 ms ≈ **15.5M it/s** | checksum 分别 `10028798257` / `1000287996517` |
| `RngNextFast` 迭代 | 100,000 / 853,597 µs ≈ **117k it/s** | 1,000,000 / 255 ms ≈ **3.9M it/s** | 显式状态 LCG，1 乘 1 模 |
| `RngNext` (xorshift32) 迭代 | 20,000 / 18,297,303 µs ≈ **1.1k it/s** | 200,000 / 405 ms ≈ **0.49M it/s** | 无位运算，3×`xor32`（每次 32 算术步），解释器用需谨慎 |
| `SerDump`（12 字段量级文档） | 2,000 / 1,064,919 µs ≈ **1.9k 文档/s** | 20,000 / 536 ms ≈ **37k 文档/s** | vs `Json.Stringify`：解释器 118k/s，native 85k/s |
| `SerParse`（同上） | 2,000 / 2,627,101 µs ≈ **0.76k 文档/s** | 20,000 / 837 ms ≈ **24k 文档/s** | vs `Json.Parse`：解释器 99k/s，native 67k/s |

解释：内建 `json.*` 是 Rust/Cranelift 侧实现，纯 Wang YAML 子集比它慢 2–130 倍（解释器差距最大）。"YAML 优先"是**格式确定性 + 可编辑性 + AOT 可用性**的选择，不是因为内建 JSON 慢；不要每帧序列化，配置加载/存档/场景保存时用。

## 4. 边界与状态

**包装既有能力**：`Math*` → `Bmath.wang` + `math.*`；`Log*` → `log.*`；`SerPut/Get/*` → `json.*` 构造器/取值器；`CollSortI64`、`RngNext` 内部的 XOR → `png.xor32`。

**新建**：集合助手（排序/去重/批量变换/yaml 读写器）、格式化、xorshift/LCG、固定时钟、路径/ID、bench。

**[blocked]（后端能力缺口，门面不依赖）**
- `Yaml.Stringify`：native AOT unsupported。
- `Yaml.Parse`：native AOT 对多位整数/浮点返回损坏 json。
- `Json.Type`：native 返回 `"number"`，解释器返回 `"int"`/`"bool"`/`"float"`；不可用。
- `Json.AsString` 非字符串：native int/bool 触发 `0xc0000005`，float 返回错误值；门面只在确定是字符串时调用。
- `Json.Keys` 顺序：native 保留插入序；门面显式排序。
- `Map.get_or`：native AOT 结果错误；门面用 `has`/`get`。
- `Set.values`：native AOT unsupported。
- `Log.InfoFields` / `Log.Level`：native AOT unsupported。因此 `LogFields(msg, fields)` 与 `LogLevel()` 在 native **[blocked]**，解释器可用；测试未覆盖 native 这两项。
- `Time.NowUs`：native AOT unsupported，所以性能测量用外部 `Stopwatch` 或解释器内 `Time.NowUs`（均不在测试断言里）。

**[planned]**
- YAML 多行块标量、锚点/别名、科学计数法浮点、非 2 空格缩进的复杂嵌套。
- 安全随机（CSPRNG）：当前 RNG 仅用于确定性仿真/测试，不用于密钥或令牌。
- `LogFields` 的 native AOT 支持（依赖 `wang_log_record` fields 句柄）。
- `LogLevel()` 的 native 镜像。

**未验证**：`LogFields` / `LogLevel` 在 native 的行为（已知 unsupported，故未跑）；wasm 后端（本次未跑，整合者如需请自行验证；旧 C++ emitter 已退役）；`RngFloat` 在极小/极大 seed 下的分布均匀性（只验证了范围与确定性，未做统计检验）。

## 5. 验证证据

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\lib\BeStdlib.wang
# ok: 3 module(s), 153 function(s), 11 struct(s)

& $w test tests\BeStdlib.test.wang -j 1
# running 12 test(s) ... result: 12 passed, 0 skipped, 0 failed, 12 total

& $w test tests\BeStdlib.test.wang -j 1 --native
# native: 12 passed, 0 failed, 0 unsupported, 1 file(s)
```

测试里的数值证据（不依赖墙钟）：

```text
BENCH math_ops=12000 checksum=37725102
BENCH rng_ops=12000 checksum=6030469
BENCH sort_unique_items=64 unique=64
```

YAML 往返测试断言：`SerDump(SerParse(text)) == text`、`text.StartsWith("config:")`（键排序跨后端一致）、嵌套 `config.ratio` / `samples[1]` 取值正确。xorshift 断言 seed=1 的前两值为 `270369` / `67634689`。

未跑全量测试（按分工由整合者执行 `be test`）。本车道未做任何 git 写操作。