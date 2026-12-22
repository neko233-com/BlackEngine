# i18n · 本地化 / 复数 / 热更 / 区域字体栈

`blackengine-i18n` 是可选的纯 Wang 包（`version = 0.1.0`，入口 [src/Lib.wang](src/Lib.wang)）。不依赖引擎 `src/`、窗口、文件系统或时钟；所有状态显式传参，无全局变量，不读随机源。可独立用于任意 Wang 工程，也可由 BlackEngine 宿主接入。

## 依赖声明

工程 `wang.toml`：

```toml
[dependencies]
i18n = { path = "../i18n" }
```

```wang
import i18n;
@Version("1")

fn main() {
    let cat = i18n.CatalogNew("en-US");
    Assert(i18n.CatalogSet(cat, "en-US", "hi", "Hello \{name\}"));
    let a = i18n.ArgsNew();
    i18n.ArgsSet(a, "name", "Wang");
    AssertEq(i18n.Format(cat, "hi", a), "Hello Wang");
}
```

本包不包含任何 Git 依赖，离线可用。本地路径依赖已用临时消费者工程通过 `wang package-graph . --json`、`wang check .` 与 `wang run src/main.wang` 验证（见末节）。

## 1. 语言目录与回退链

- 代码规范化 `NormalizeCode`：接受 `-` / `_`，输出 BCP47 风格 `zh-Hans-CN`、`en-US`、`pt-BR`、`es-419`。语言小写、4 字母脚本首字母大写、2 字母或 3 位数字区域大写、其余子标签小写；最多 4 段。空串、非法字符、超长返回 `""`。
- `CatalogNew(defaultCode)` 注册默认语言并设为活动语言。默认码非法时返回空目录并记录 `errors=1`。
- `CatalogAdd(cat, code)`：自动回退——精确区域 → 语言/脚本父标签 → 默认语言；仅注册已存在的父标签。
- `CatalogAddWithFallback(cat, code, fallback)`：显式回退；`fallback` 必须已注册且不能自指；`fallback == ""` 表示显式终止回退链（不再落默认语言）。`CatalogFallback` 对终止链返回 `""`。
- 查找 `LookupIn(cat, code, key)` / `Lookup(cat, key)`：从请求码（未注册码也按规范化父标签逐级上溯）沿回退链查找，命中返回实际语言码和 `fallback` 标记。全部未命中时 `missing += 1`，返回 `ok=false`、`text="!" + key`。
- 活动语言 `CatalogSetActive`：未知语言返回 `false`，保留原活动语言；成功后可立即用 `Format` / `Plural` 切换输出，无需重启。
- 诊断：`CatalogError`、`CatalogErrorCount`、`CatalogMissingCount`、`CatalogResetCounters`、`CatalogSummary`、`CatalogCount`、`CatalogCodeAt`、`CatalogKeys`（排序输出）。
- 覆盖：`CoverageIn` / `CoverageText` 以默认语言键集为总数，探针不污染 `missing`；`MissingKeys` 返回排序后的缺失键。

限制：语言最多 256，单语言消息最多 8192，单次加载最多 4096 行，键最长 128 字符，值最长 8192 字符，回退最多 16 跳。

## 2. 占位符、转义与复数

消息文本中的占位符与转义在格式化阶段一次处理：

- 命名占位符 `{name}`；提供则替换，未提供保留原文并计入 `unresolved`。
- `{{` / `}}` 输出字面花括号；`\{` / `\}` 输出字面花括号（可在 Wang 源码里写 `"\{name\}"` 存原始占位符）。
- `\\`、`\n`、`\r`、`\t`、`\"`；未知转义或结尾悬空反斜杠写入 `FormattedText.error`，不静默吞字。
- `FormatTextDiag` 返回 `text / replaced / unresolved / error`；`FormatText` 只取文本。
- 加载器只校验转义写法、不预解码，因此文件里写 `line = a\nb` 存入原文 `a\nb`，格式化时输出换行。值两侧空白在加载时被 `Trim`。
- `EscapeText` 供导出字面量，与 `FormatText` 往返一致。

复数类别 `PluralCategory(code, count)`（整数，负数取绝对值）：

| 语言 | 规则摘要 |
| --- | --- |
| `ar` | zero(0)、one(1)、two(2)、few(3–10)、many(11–99)、other |
| `ru/uk/be/pl/sr/hr/bs` | one、few、many、other（标准 Slavic 取模规则） |
| `cs/sk` | one(1)、few(2–4)、other |
| `fr/pt` | one(0,1)、other |
| `zh/ja/ko/th/vi/id/ms/tr/fa` | 仅 other |
| 其他（含 `en`） | one(1)、other（无 `two/few/many/zero`） |

`PluralHitIn(cat, code, key, count, a)` 依次在该语言中查找 `key.<category>` → `key.other` → `key`，都缺失才走回退链（避免英文界面被回退语言的特殊类别顶替）；找到后自动写入参数 `n` 并格式化。`PluralIn` / `Plural` 返回文本；全部缺失时 `missing += 1`、`text="!" + key`。`PluralHitIn` 额外返回命中的 `key / category / code / fallback`。

## 3. 消息包加载与热更

纯文本 `key=value` 行：`#` 注释、空行忽略、CRLF 兼容；首个 `=` 分割，键不能含空白、不能过长；值必须通过转义语法校验。

- `CatalogLoad(cat, code, text)`：加载并合并进已注册语言；先完整解析到临时表，任一行失败整包拒绝，`LoadResult.count` 为失败前已解析条数，`line` 为出错行号，已有数据不变。
- `CatalogLoadReplace(cat, code, text)`：成功时整表替换，失败保持旧表。
- `ApplyPack` / `ApplyPackChecked` / `ApplyPackReplace` / `ApplyPackReplaceChecked`：热更入口。
  - 规范化语言码；非法码、负 revision 拒绝。
  - `Checksum(text)` 为确定性 64 位整数多项式校验（模 `1000000007`，非 0）；`*Checked` 传入期望校验和（`0` 表示不校验），不匹配即拒绝。
  - 同一语言要求 `revision` 严格大于当前已应用版本，否则以 `stale revision` 拒绝；旧版本数据保持完整。
  - 解析仍为事务式：解析失败不改动活动目录、不提升版本。
  - 通过后合并（或替换）消息表，写入 `revision` 与 `checksum`。目录中尚不存在的合法语言码会按自动回退规则注册后再提交。
- `CatalogRevision` / `CatalogChecksum` 读回当前版本与校验和。

## 4. 字体描述符与区域字体栈

不解析 TTF/OTF 二进制；宿主只提供描述符（键、路径/资源引用、字族、脚本、区域、字重、优先级），由引擎端按路径加载。

```wang
let book = i18n.FontBookNew();
Assert(i18n.FontAdd(book, "cjk-tw", "fonts/tw-cjk.ttf", "TW Han", "Hani", "TW", 500, 1));
let stack = i18n.FontResolveChar(book, "zh-Hant-TW", "漢");
AssertEq(i18n.FontStackText(stack), "cjk-tw");
```

`FontAdd(book, key, path, family, script, region, weight, priority)` 校验：键非空、≤64、无空白、不以保留前缀 `bind.` 开头且唯一；路径非空 ≤512；字族 ≤128；脚本为空或 4 字母；区域为空或 `AA` / `999`；`weight` 0–1000；`priority` 0–100000；最多 256 个字体。非法输入返回 `false` 并累计 `FontErrorCount`。

解析顺序 `FontResolve(book, code, script)`：

1. 请求脚本：显式 `script`（空则从语言码脚本子标签或语言推断，如 `zh/ja → Hani`、`ru → Cyrl`、`ar → Arab`）。
2. 显式绑定优先：按 `locale → 父标签` 上溯查 `FontBind`；依次尝试 `请求脚本`、`""`、以及当前语言码的脚本提示。命中即按绑定顺序返回（跳过不存在的键）。
3. 自动打分：脚本不兼容（非空且不同组）直接排除；同脚本 `+2`、同 CJK 组 `+1`、字体脚本为空 `+0`；请求脚本为空时，字体脚本为空 `+2`、`Latn +1`、其余 `0`。区域：有区域要求的字体仅在语言码区域完全一致时保留并 `+1`，语言码无区域时排除区域专用字体。按 `分数降序 → priority 升序 → 注册序` 稳定排序。无专用脚本字体时，空脚本/通用字体仍作为末尾回退保留。

`ScriptOfChar(ch)` 按首个 Unicode 标量判定 `Latn/Hani/Kana/Hang/Cyrl/Grek/Hebr/Arab/Thai/Deva`；组合符号、emoji、未知返回 `""`，此时 `FontResolveChar` 退回区域默认栈。

`FontBind(book, code, script, keys)` 运行时覆盖绑定：键必须全部已存在且不重复，同一 `code+script` 覆盖，最多 512 条；`FontUnbind` 移除。覆盖绑定不改变 revision，适合本地会话设置。

字体包热更（原子替换描述符与绑定）：

```wang
let v2 = "bind.zh-Hant-TW.Hant = cjk2, latin2\n" +
         "cjk2 = fonts/c2.ttf ; Han2 ; Hani ; TW ; 500 ; 1\n" +
         "latin2 = fonts/l2.ttf ; Lat2 ; Latn ; TW ; 400 ; 2\n";
let sum = i18n.Checksum(v2);
let r = i18n.FontLoadChecked(book, 2, sum, v2);
Assert(r.ok);
AssertEq(i18n.FontStackText(i18n.FontResolve(book, "zh-Hant-TW", "Hant")), "cjk2,latin2");
```

格式：

- 字体行：`key = path ; family ; script ; region ; weight ; priority`（后 5 项可省略，默认空/空/400/100；脚本与区域须合法）。
- 绑定行：`bind.<locale>[.<script>] = key1, key2, ...`（1–32 个不重复键，必须全部在本包中定义）。

`FontLoad` / `FontLoadChecked`：`revision` 必须严格大于 `book.revision`（负值拒绝），校验和可选；解析、绑定引用校验、上限检查全部成功后才一次性替换。陈旧版本、校验和不符、未知引用、非法字段、重复键/绑定全部拒绝并保留旧字体集合与旧绑定。`FontRevision / FontChecksum / FontSummary / FontError / FontErrorCount / FontResetCounters / FontKeyAt / FontFind / FontBindingAt` 提供诊断。

`FontBind` 成功时保存键列表的独立副本。修改传入的列表不会改变已有绑定，再次调用 `FontBind` 才会替换它。`FontFind`、`FontBindingAt`、`FontResolve` 和 `FontResolveChar` 返回独立快照。调用方可以跨字体包热加载保留快照，需切换到新资源时重新查询。

## 公开 API 一览

- 元信息/限制：`Version`、`MaxLocales`、`MaxMessagesPerLocale`、`MaxTextLines`、`MaxKeyLen`、`MaxValueLen`、`MaxFonts`、`MaxBindings`、`MaxFallbackSteps`
- 代码/校验：`NormalizeCode`、`LanguageOf`、`LocaleRegion`、`LocaleScript`、`Checksum`
- 参数/格式化：`Args`、`ArgsNew`、`ArgsSet`、`ArgsSetInt`、`ArgsCount`、`FormattedText`、`FormatTextDiag`、`FormatText`、`EscapeText`
- 目录：`Catalog`、`LocaleEntry`、`CatalogNew`、`CatalogAdd`、`CatalogAddWithFallback`、`CatalogHas`、`CatalogCount`、`CatalogCodeAt`、`CatalogDefault`、`CatalogActive`、`CatalogFallback`、`CatalogSetActive`、`CatalogSet`、`CatalogHasKey`、`CatalogRevision`、`CatalogChecksum`、`CatalogError`、`CatalogErrorCount`、`CatalogMissingCount`、`CatalogResetCounters`、`CatalogKeys`、`CatalogSummary`
- 查找/复数：`MessageHit`、`LookupIn`、`Lookup`、`FormatIn`、`Format`、`PluralHit`、`PluralCategory`、`PluralHitIn`、`PluralIn`、`Plural`
- 加载/热更：`LoadResult`、`ReloadResult`、`CatalogLoad`、`CatalogLoadReplace`、`ApplyPack`、`ApplyPackChecked`、`ApplyPackReplace`、`ApplyPackReplaceChecked`
- 覆盖：`Coverage`、`CoverageIn`、`CoverageText`、`MissingKeys`
- 字体：`FontFace`、`FontBinding`、`FontBook`、`FontLoadResult`、`FontBookNew`、`FontAdd`、`FontFind`、`FontCount`、`FontKeyAt`、`FontBind`、`FontUnbind`、`FontBindingAt`、`FontBindingCount`、`FontResolve`、`FontResolveChar`、`ScriptOfChar`、`FontStackText`、`FontLoad`、`FontLoadChecked`、`FontRevision`、`FontChecksum`、`FontSummary`、`FontError`、`FontErrorCount`、`FontResetCounters`

## 本地验证

macOS 宿主从仓库根目录执行，使用本机 release 编译器。

```powershell
. ./scripts/guard.ps1
$env:WANG_EXE = (Resolve-Path ../wang/target/release/wang).Path
$w = Get-Wang
$test = "packages/i18n/tests/I18n.test.wang"
Invoke-BeProcess $w @("check","packages/i18n/src/Lib.wang","--ownership") 45
Invoke-BeProcess $w @("check",$test,"--ownership") 45
Invoke-BeProcess $w @("test",$test,"--strict") 45
Invoke-BeProcess $w @("test",$test,"--native","--strict") 55
```

本次单包验收中，库与测试入口均通过所有权检查。严格 VM 和 native 各通过 12 项，无跳过。覆盖事务替换、回退链、参数格式化、字体绑定重写和快照隔离。

此前的临时消费者工程使用 `[dependencies] i18n = { path = ".../packages/i18n" }` 验证了 `wang package-graph . --json`、`wang check .` 和 `wang run src/main.wang`。本次未重跑消费者工程。

未验证 / 边界：

- Windows、Linux 和编辑器集成未验证。
- 本包只解析描述符和字体栈。引擎宿主负责读取 TTF/OTF、解析轮廓和排版。将上述命令的 `$test` 改为 `tests/DynamicFont.test.wang` 可复验组合路径。该入口已通过严格所有权检查，严格 VM 和 native 各通过 10 项，包含 i18n 字体栈、真实 TTF/CFF1、GPOS 字距、GSUB 连字和热加载回滚。详见[动态字体](../../docs/dynamic-font.md)。
- 引擎的 `FontStoreFace` 和 `FontStoreResolve` 会复制并重新解析整份字体，返回拥有独立缓存的快照。按帧绘制请使用 `FontStoreDrawChar` 或 `FontStoreDrawText`，直接复用已注册字体及其字形缓存。只查询字体键时使用 `FontStoreResolvedKey`。
- 复数规则覆盖上表语言；未列语言走 `one/other` 默认，不含分数复数（仅整数计数）。
- 加载器为简单 `key=value`，不支持多行值、嵌套结构或引号包裹；值两侧空白会被裁剪，需保留前导空白时请用 `\{`/转义或宿主直接调用 `CatalogSet`。
- Git 依赖 `wang get` 与锁文件未验证（无外部依赖需求）。
