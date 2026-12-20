# .asmdef 模块定义与可达性裁剪

`src/tools/Asmdef.wang` —— Unity 风格 `.asmdef`，但纯 Wang、不依赖 builtin json。目标：**库不用就能裁掉**，减小首包。

- 模块定义：名字 / root 命名空间 / 必需与可选引用 / define 约束 / 平台 include-exclude / `allowUnsafe`（纯文档）/ `testAssembly`（标记）。
- 文本格式：确定性子集，固定键序可往返；`#` 注释、`key: value`、逗号列表、`[section]`。
- 图：`register` / `resolve` / `validate`，重复名、缺失引用、循环依赖、平台不匹配显式拒绝。
- 裁剪：入口名集合 BFS → `retained` / `excluded`；`disabled` 列表优先于引用（手动关掉，且不再展开其依赖）。
- 无全局可变状态（AOT 安全）：图与结果都是对象参数传递；无顶层 `var`，无跨调用全局单例。

## 文本格式

```
# 注释；行内 # 亦为注释
name: be.game            # 模块名，唯一
root: Be.Game
references: be.math, be.core      # 必需依赖，逗号分隔
optionalReferences: plugin.hotreload   # 可选：缺失不报错
defineConstraints: UNITY_EDITOR,!UNITY_SERVER  # 全部满足；! 前缀=不得存在
allowUnsafe: false        # 纯文档：本引擎无 unsafe，记录但不改变行为
testAssembly: false       # 测试程序集标记；裁剪无特殊语义
[platforms]
include: windows, android # 空 = 全部平台
exclude: web              # 优先于 include
```

解析规则：按 `\n` 切行 → `trim()` → 截去首个 `#` 及其后内容 → 空行跳过 → `[section]` 切段 → `key: value` 按首个 `:` 切 → 值按 `,` 切、逐项 `trim`、丢弃空项。未知键 / 未知段忽略（不静默改已知字段）。`serialize_asmdef` 输出固定键序与固定段序；`parse(serialize(d))` 与 `d` 逐字段相等，且二次序列化字节一致。

## 图语义

| 操作 | 行为 |
|---|---|
| `register(g, def)` | 空名或重复名 → 返回错误串，图不变；否则追加到注册序末尾。成功返回 `""`。 |
| `register_text(g, text)` | 解析后 `register`。 |
| `resolve(g)` | `{ ok, errors }`：必需引用指向图中不存在的名字 → `missing reference: <模块> -> <名字>`；迭代 DFS 三色找环 → `cycle detected: <模块> -> <名字>`。可选引用缺失不报错。 |
| `platform_matches(def, platform)` | `platform` 空 = 不检查；exclude 命中 → false；include 非空且未命中 → false；否则 true。 |
| `constraints_satisfied(def, defines)` | 每条约束必须满足：`!X` 要求 `X` 不在 `defines`；`X` 要求 `X` 在 `defines`。 |
| `validate(g, platform, defines)` | `{ ok, errors }`：先收 `resolve` 错误，再按注册序追加平台不匹配与 define 约束不满足。传 `platform=""` 跳过平台检查。一次性门禁。 |

- 循环检测为**迭代 DFS**（显式节点 / 游标栈），不递归，AOT 安全；只走图中存在的边（缺失边由 `resolve` 单独报，不重复）。
- 所有错误与列表按**注册序**输出，双跑逐字节一致。

## 可达性裁剪

`prune(g, entries, disabled) -> PruneResult { retained, excluded, disabled_hits }`

1. `entries` 中存在于图、且不在 `disabled` 的模块入队（BFS 根）。
2. 出队时展开必需引用 + 可选引用中存在于图且未被禁用的名字。
3. `disabled` 命中即不入队 → `excluded`，且不展开它的依赖（手动禁用优先于引用）。
4. `retained` / `excluded` 按**注册序**输出（不是发现序），确定性。
5. `disabled_hits` 为 `disabled` 中确实存在于图里的名字，按 `disabled` 顺序去重。

`prune_stats(g, res) -> AsmStats { total, retained, excluded, disabled }`；`stats_text` → `modules=N retained=N excluded=N disabled=N`；`prune_summary` 追加三段名单。

平台 / define 过滤**不参与** `prune`（它们属 `validate` 门禁）；这样裁剪只由引用与手动禁用决定，职责单一。

## 与现有库对照

测试用现有叶子模块名建图：`be -> core -> be_math`，另注册 `tilemap` / `trail` / `tween` / `asmdef` 四个未被入口引用的叶子。入口 `[be]`、无禁用 → `retained = [be, core, be_math]`，`excluded = [tilemap, trail, tween, asmdef]`（`excluded=4`）。证明未引用的库被裁掉。

另有：`app -> tilemap, tween`，`tilemap -> be_math`，禁用 `[tilemap]` → `retained = [app, tween]`，`excluded = [tilemap, be_math]`，`disabled_hits = [tilemap]`；即使 `tilemap` 被 `app` 引用，仍被手动关掉，其依赖 `be_math` 也未被传递拉入。

## 命令行（`be asmdef`）

`src/tools/AsmdefCli.wang` 是纯 Wang 入口，经 `tools/asmdef.ps1` 走内容寻址构建缓存编译为原生二进制；`tools/be.ps1` 注册 `asmdef` 子命令。CLI 只读：不创建、修改或删除扫描目录下的任何文件。

```
be asmdef validate <dir> [--platform P] [--define D,D]
be asmdef prune    <dir> --entries a,b [--disabled x,y]
```

- 递归扫描 `<dir>` 下所有 `*.asmdef`（按相对路径排序，确定性），逐个解析注册。
- `validate`：门禁。注册错误（空名 / 重复名）+ `resolve` 错误（缺失必需引用 / 循环依赖）+ 平台不匹配 + define 约束不满足，逐条写入 `errors`；`ok=false` 时退出码 1。
- `prune`：入口集合 BFS 可达性裁剪。输出 `retained` / `excluded` / `disabledHits` 与 `stats { total, retained, excluded, disabled }`。平台 / define 过滤不参与 prune（职责属 validate 门禁）。
- 未知动作、未知参数、缺失目录、缺失必需参数、注册失败：输出 `ok:false` 信封并以非零退出码退出；全程不写盘。

输出为一行 JSON（`format: blackengine.asmdef/1`）。validate 信封：

```json
{ "action":"validate", "dir":"...", "ok":true, "files":4, "modules":4, "errors":[] }
```

prune 信封：

```json
{ "action":"prune", "dir":"...", "ok":true, "entries":["app"], "disabled":["tilemap"],
  "retained":["app","tween"], "excluded":["tilemap","be_math"], "disabledHits":["tilemap"],
  "stats":{ "total":4, "retained":2, "excluded":2, "disabled":1 } }
```

失败信封：`{ "format":"blackengine.asmdef/1", "ok":false, "error":"..." }`。

## 公开接口（供 docs/interface-lock.md 收录）

```wang
// src/tools/Asmdef.wang
pub class AsmDef { name: string; root: string; references: List<string>; optional_refs: List<string>; define_constraints: List<string>; platforms: List<string>; exclude_platforms: List<string>; allow_unsafe: bool; test_assembly: bool; }
pub class AsmGraph { defs: List<AsmDef>; }
pub class ResolveResult { ok: bool; errors: List<string>; }
pub class ValidateResult { ok: bool; errors: List<string>; }
pub class PruneResult { retained: List<string>; excluded: List<string>; disabled_hits: List<string>; }
pub class AsmStats { total: int64; retained: int64; excluded: int64; disabled: int64; }
pub fn int_text(v: int64) -> string
pub fn def_new(name: string, root: string) -> AsmDef
pub fn def_eq(a: AsmDef, b: AsmDef) -> bool
pub fn def_add_ref(d: AsmDef, name: string)
pub fn def_add_optional_ref(d: AsmDef, name: string)
pub fn def_add_constraint(d: AsmDef, expr: string)
pub fn parse_asmdef(text: string) -> AsmDef
pub fn serialize_asmdef(d: AsmDef) -> string
pub fn graph_new() -> AsmGraph
pub fn find(g: AsmGraph, name: string) -> int64          // -1 when absent
pub fn register(g: AsmGraph, d: AsmDef) -> string        // "" ok
pub fn register_text(g: AsmGraph, text: string) -> string
pub fn def_count(g: AsmGraph) -> int64
pub fn def_at(g: AsmGraph, i: int64) -> AsmDef
pub fn def_names(g: AsmGraph) -> List<string>
pub fn resolve(g: AsmGraph) -> ResolveResult
pub fn platform_matches(d: AsmDef, platform: string) -> bool
pub fn constraints_satisfied(d: AsmDef, defines: List<string>) -> bool
pub fn validate(g: AsmGraph, platform: string, defines: List<string>) -> ValidateResult
pub fn prune(g: AsmGraph, entries: List<string>, disabled: List<string>) -> PruneResult
pub fn prune_stats(g: AsmGraph, res: PruneResult) -> AsmStats
pub fn stats_text(s: AsmStats) -> string
pub fn prune_summary(g: AsmGraph, res: PruneResult) -> string

// src/tools/AsmdefCli.wang（CLI 入口）
pub fn split_csv_list(v: string) -> List<string>
pub fn run(args: List<string>) -> string   // 纯入口：参数 -> 一行 JSON 信封
```

## 验证

```powershell
# 纯逻辑模块 + CLI 入口 + CLI 纯函数测试
& $w check src\tools\Asmdef.wang
& $w check src\tools\AsmdefCli.wang
& $w test tests\Asmdef.test.wang -j 1
& $w test tests\Asmdef.test.wang -j 1 --native
& $w test tests\AsmdefCli.test.wang -j 1
& $w test tests\AsmdefCli.test.wang -j 1 --native

# 端到端（Linux VM，pwsh 7.7）：fixture 覆盖 validate 正常 / 平台与 include-exclude /
# define 约束 / 缺失引用 / 循环 / prune 保留-排除-禁用截断 / 坏文件拒绝 / 未知输入
pwsh -File tools\test-asmdef.ps1
```

结果（2026-12-20 Linux VM 实测）：

| 命令 | 结果 |
|---|---|
| `check src/tools/Asmdef.wang` | `ok: 1 module(s), 36 function(s), 6 struct(s)` |
| `check src/tools/AsmdefCli.wang` | `ok: 4 module(s), 117 function(s), 12 struct(s)` |
| `check tests/AsmdefCli.test.wang` | `ok: 5 module(s), 121 function(s), 12 struct(s)` |
| `test tests/Asmdef.test.wang -j 1` | `15 passed, 0 skipped, 0 failed, 15 total` |
| `test tests/Asmdef.test.wang -j 1 --native` | `native: 15 passed, 0 failed, 0 unsupported, 1 file(s)` |
| `test tests/AsmdefCli.test.wang -j 1` | `4 passed, 0 skipped, 0 failed, 4 total` |
| `test tests/AsmdefCli.test.wang -j 1 --native` | `native: 4 passed, 0 failed, 0 unsupported, 1 file(s)` |
| `test-asmdef.ps1` 端到端 | `ok: true, modules=4, rejections=10`（15 个 fixture 文件，无副作用落盘） |

纯逻辑 15 个用例：解析往返、注释/段/逗号解析、重复名、空名、缺失引用、可选缺失放行、循环、自环、平台 include/exclude、define 正负约束、`validate` 三类错误齐报、BFS 传递依赖、禁用优先且截断传递、禁用入口、未引用叶子排除、双跑一致。CLI 4 个用例：CSV 拆分 trim/丢空、未知动作 / 缺参 / 未知参数失败信封。

## 边界 / 未验证

- CLI 只做目录扫描与内存内图运算；不写盘（无 sidecar、无清单落盘、不生成 `.asmdef`）。
- `--platform` 取单个值；`--define` / `--entries` / `--disabled` 均为逗号分隔列表。
- 传入路径是文件而非目录、或目录不可读时由宿主 IO 报错；CLI 内未做 stat 类型预判。
- `docs/interface-lock.md` 未在本车道更新；上方已列全量签名，整合者需追加。
- 未跑 `be test` 全仓套件（单文件 VM + native 与端到端已覆盖；全仓整合由主 agent 执行）。