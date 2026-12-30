# Text Animation Component · 文字动画组件

`blackengine-text-animation` 是可选的纯 Wang 包。适合对白、任务提示、战斗文字和打字机叙事。包入口 [src/Lib.wang](src/Lib.wang) 无物理窗口、字体、设备或时钟依赖；使用独立的 wang-gui/input 纯 Unicode17 模块。当前开发检查点的 Git 依赖已用官方 Wang 1.0.11 生成 v3 锁，固定 GuiInput 到 `7c16d615cfb66376ab27c90c686f8d6388d0a31a`。Wang 1.0.11 的混合本地 path + 传递 Git 图会明确拒绝（`E_GIT_PACKAGE_SCOPE`），不能把旧本地路径消费方式假装兼容。消费方使用全 Git 包图和已审核完整提交，不用浮动 main。下面只是开发图声明，独立公共安装验收仍待完成。

```toml
[dependencies]
TextAnimation = { git_package = { origin = "https://github.com/neko233-com/BlackEngine", branch = "main", subdir = "packages/text-animation" } }
```

```wang
import TextAnimation;
@Version("1")

fn main(){
    const c=TextAnimation.Create();
    Assert(TextAnimation.Register(c,"lift",101));
    Assert(TextAnimation.Typewriter(c,3));
    Assert(TextAnimation.SetText(c,"你好，[wave amp=6][lift height=4]世界[/lift][/wave]！"));
    TextAnimation.Sample(c,12);
    var i:int32=0;
    while(i<c.calls.Len()){
        const call=c.calls.Get(i);i+=1;
        if(call.active && call.effectId==101){
            const g=c.glyphs.Get(call.index);
            g.Offset(0,0-TextAnimation.Param(call,"height",2));
        }
    }
}
```

## 每帧使用

1. 文字变化时调用 `SetText` 解析带标签内容。显示玩家输入时用 `SetPlain`，方括号按原文显示。成功后从 0 tick 开始，保留当前打字速度和注册表。失败返回 `false`，读取 `c.error`，之前的文本、时间、时间线、姿态和扩展调用仍有效（事务式替换）。
2. 使用全部 `c.glyphs` 的 `text` 一次性测量并排版，保留尚未显示的簇所占位置。每帧传入绝对整数时间 `Sample(c,tick)`，限定在 0 至 10¹²。可向前、向后或重复采样，结果只由绝对 tick 和文本决定；采样原地重置姿态，复用字簇与扩展调用记录，不分配时间线。
3. 按顺序处理 `c.calls` 中 `active` 的记录，随后绘制 `visible` 的字簇。将 `dx`、`dy` 加到原始锚点，向右、向下为正。以字簇中心缩放，`scale=1000` 表示原尺寸。`rgb` 默认白色，`alpha` 范围 0–255。只修改姿态字段，把标签、参数、索引和时间当作只读数据。
4. `Typewriter(c,step)` 设定全局间隔，默认 0。第一簇在 0 tick 出现，当前簇的间隔决定下一簇何时出现，空格也计数。`shown` 为已出现簇数，`revealEnd` 为最后一簇出现的时刻，`revealProgress` 为 `shown*1000/glyphs.Len()`（空文本为 1000）。`complete` 表示全部揭示，最后一簇的淡入、淡出、弹跳、缩放、滑入仍可能继续。`Skip(c)` 立即揭示并结束时间型效果（淡入到 255、淡出到 0、弹跳到落点、缩放到 `to`、滑入到 0），保持波浪、抖动、彩虹与颜色。`Restart(c)` 取消跳过并回到 0 tick。

## 标签

用 `[wave]局部[/wave]` 形式，参数以空格分隔。`[[` 输出一个左方括号。可嵌套，偏移叠加，透明度相乘，缩放相乘，内层颜色、局部打字速度和大小写装饰优先。未知标签与重复参数在解析时拒绝。

| 标签与默认值 | 作用及范围 |
| --- | --- |
| `[type step=2]` | 每簇间隔 0–1000000 tick，0 表示同时出现 |
| `[wave amp=4 period=32 step=2]` | 整数抛物线半波，step 为相邻簇相位差，单位 tick |
| `[shake amp=2 period=3 seed=0]` | 每隔 period tick 更新一次，按种子、全局簇索引和时刻确定两个轴的偏移 |
| `[fade duration=12]` | 从单簇出现时开始线性淡入 |
| `[fadeout duration=12]` | 从单簇出现时开始线性淡出，结束后 `alpha=0` |
| `[bounce amp=8 duration=12]` | 每簇出现后上弹再回落，最高点缩放到 125% |
| `[scale from=1000 to=1250 duration=12]` | 出现后 `from` 线性变到 `to`，与当前 `scale` 相乘；`from`/`to` 为 0–8192 的千分比 |
| `[slide dx=-24 dy=0 duration=12]` | 出现时从 `(dx,dy)` 线性滑到 `(0,0)`；偏移 -4096–4096，结束后归零 |
| `[jitter amp=2 period=3 seed=0]` | 每簇独立相位的整数噪声偏移，`amp` 0–4096，`period` 1–1000000，种子非负 |
| `[rainbow period=48 step=2 phase=0]` | RGB 六段线性色环；`phase` 为当前 tick 偏移 0–1000000，`step` 为相邻簇相位差 0–1000000，`period` 1–1000000 |
| `[uppercase]` / `[lowercase]` | 解析时对范围内字簇 `text` 做大写/小写转换（Wang 字符串大小写，含 Unicode）；无参数 |
| `[color rgb=#55ccff]` | 必填六位十六进制或 0–16777215 的十进制 RGB |

`amp` 为 0–4096 的布局单位，`period` 与 `duration` 为 1–1000000 tick，`step` 为 0–1000000 tick，种子为非负整数。所有数值均为整数，十进制最多八位数字（负数另带符号）。未知标签、错误闭合、重复参数、未知内置参数和越界值都会被拒绝。

`uppercase`/`lowercase` 在替换文本时执行，可嵌套，内层覆盖外层；例如 `[uppercase]a[lowercase]B[/lowercase]c[/uppercase]` 得到 `A`、`b`、`C`。大小写转换可能改变字符数（如 `ß`），宿主应按转换后的 `glyphs` 重新测量宽度。`rainbow` 直接设置 `rgb`，与 `color` 按文档顺序覆盖；`scale` 与 `bounce` 相乘叠加，其余效果按文档顺序叠加偏移/透明度。

## 进度、时间线与事件

所有进度与事件均为纯整数、与渲染器无关，可从宿主 HUD、对话系统或音效触发器读取：

- `Glyph.age`：该簇自出现起经过的 tick，未出现时为 0。
- `Glyph.appear`：计划出现 tick（打字机时间线）。
- `Component.revealProgress`：整体揭示进度 0–1000；`shown` 与 `complete` 同前。
- `Effect.active`：该标签范围内至少有一个已显示簇；`Effect.progress`：该范围内已显示簇数 `*1000/count`，空范围为 1000。每帧 `Sample` 重新计算，可用于“效果完成/激活”判定。
- `Component.words`：`Word{first,last}` 列表，闭区间全局簇索引。分隔符为单字节 ASCII 控制/空格（`<=32`）、CRLF 簇与 U+3000；其余字符留在词内。
- `Component.milestones`：按 `tick` 非降序排列的 `Milestone{tick,index,kind}` 列表。`kind` 用 `GlyphMilestone()`（=1，簇揭示）、`WordMilestone()`（=2，词首揭示）、`CompleteMilestone()`（=3，全部揭示完成，`index=glyphs.Len()`）或直接使用 `1`/`2`/`3`。同一 tick 按构造顺序稳定排序（词首事件先于该簇揭示事件，完成事件最后）。
- `NextMilestone(c,tick)`：返回第一个 `milestone.tick > tick` 的列表下标，没有则 `-1`。
- `MilestonesAtOrBefore(c,tick)`：返回前导 `milestone.tick <= tick` 的数量，可用于逐帧消费 `[已消费数, 新数量)` 区间触发对白/音效。

`milestones` 与 `words` 只在 `SetText`、`SetPlain` 或 `Typewriter` 改变揭示时间线时重建，`Sample` 不分配、不修改列表。

## 自定义效果

`Register(c,name,id)` 使用业务指定的正整数 ID，跨组件保持同一约定即可。名称和参数名用小写英文字母开头，只包含小写字母、数字和下划线，最多 32 个字符。名称或 ID 冲突、内置标签重名均返回 `false`。自定义参数支持带负号的十进制整数，由宿主校验业务范围。

每个自定义标签按打开顺序生成一组记录，组内按簇索引递增。`call.index` 是全局索引，`local` 是标签内零基索引，`count` 为该组簇数。`tick` 是当前绝对时间，`age` 是相对原计划揭示时刻的非负时间。跳过时若要让自定义效果直接进入终态，可读取 `c.skipped`。在每次 `Sample` 后执行扩展，使用 `Param(call,name,fallback)` 读取参数。示例 [Sheet.wang](examples/Sheet.wang) 实现了交替上下移动的 `zigzag`。

## 限制与一致性

单次输入最多 8192 个 Unicode 标量，含标签。最多嵌套 16 层，每个标签最多 16 个参数。组件使用 wang-gui/input 的单一 Unicode 17 UAX29 rev47 字素分割器，支持正确的组合、Hangul、Indic、emoji/RI、CRLF 等扩展字素边界；标记位置以去标记后的精确 UTF8 字节偏移验证，禁止切断字素。每次事务式文本替换最多 32768 字节、8193 个边界，只执行一次分割（创建该共享分割器的一次有限属性表解码），帧采样不分割、不放大缓存。大小写装饰仍按原先已分割簇应用，复杂文字塑形、双向布局和字体回退仍需宿主提供。示例的 BlackEngine 5×7 字体仅覆盖 ASCII，中文分簇由测试验证。

## 本地复验

当前新开发图：官方 Wang 1.0.11 Mac ARM64，CWANG=0，精确 GuiInput 依赖 v3 lock SHA256 `40378a4add1252fc38c0ccaad15582670c0e0d8d508ad08be1d3cbdbfd88f142`。严格所有权 0 诊断（8 模块/276 函数），Source/WBC/native 各 17/17，含原 16 个用例原样和新增 Hangul/Indic/ZWJ/Prepend、标记切断事务性拒绝。仅包内真实合成测试，不代表独立外部 Git 安装、字体塑形、物理 GUI 或整个引擎。


以下原有引擎脚本和 5×7 离屏示例记录均为历史验证，不能代表当前 Wang 1.0.11。当前独立纯组件实际验收已完成：官方 Wang 1.0.11 Linux x64（限定 experimental），CWANG=0。源码提交 `0531708d406f8cc05a6fc1bc2098371fce5cb783`，tree `9e21ca9f80217bde3049508612bdfe7d70b61231`；[run 52766028379](https://github.com/neko233-com/BlackEngine/actions/runs/52766028379)，证据归档 16,979 字节，SHA256 `7506539fc63070ff3af65e47f9c1f32e9d9ccf2b0efd36549cb1b4a0df104d36`。 Component 7 + Extended 9，严格所有权 0 诊断，Source/WBC/native 各 16/16，无失败或不支持。未重复物理窗口、字体验收或离屏示例，不代表完整 Unicode 字素/塑形。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$d = 'packages/text-animation'
$entry = "$d/examples/Sheet.wang"
Invoke-BeProcess $w @('check', "$d/src/Lib.wang", '--ownership') 45
Invoke-BeProcess $w @('check', $entry, '--ownership') 45
foreach ($unit in 'Component', 'Extended') {
    $test = "$d/tests/$unit.test.wang"
    Invoke-BeProcess $w @('check', $test, '--ownership') 45
    Invoke-BeProcess $w @('test', $test) 60
    Invoke-BeProcess $w @('test', $test, '--native') 60
}
```

继续运行 [examples/Sheet.wang](examples/Sheet.wang) 可在临时目录生成 640×344 离屏 PNG 并核对摘要。macOS 原生实测帧哈希为 `2781354463229811`，与历史 Windows 记录一致。引擎写入方式调整前后，PNG 均为 660942 字节，SHA-256 均为 `3A339FCAB9E3A2F0716788E7C8F8E699CAD69B0B564BBA9BB5DF7FE721E7BF46`。本轮未运行 Windows、Linux 或窗口测试。

```powershell
$run = New-BeRunCache
try {
    $built = Invoke-BeBuildBin -Wang $w -Entry $entry -Root $PWD.Path -OutDir $run.FullName -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 120
    Push-Location $run.FullName
    try {
        Invoke-BeProcess $built.Exe.FullName @() 45
        Get-FileHash -LiteralPath ./text-animation.png
    } finally { Pop-Location }
} finally { Close-BeRunCache $run }
```

## 0.2.0 stable source package qualification

Immutable [text-animation-v0.2.0](https://github.com/neko233-com/BlackEngine/releases/tag/text-animation-v0.2.0)
selects commit `3a76a3490461499ac5295365d92d9ff08fcbf2ca`. The exact
installed all-Git external consumer qualified on official Wang 1.0.11
Linux x64 stock0, using the two exact TextAnimation and GuiInput source
generations, no lock update, strict ownership and a representative
entry-point call. Both original test files were adapted only at the
single import declaration: 8+9=17 cases passed each Source VM, WBC
and native (zero failures, skips or unsupported). The earlier Mac ARM64
package qualification was also 17/17 in all three modes.

[Free hosted run 52772792214](https://github.com/neko233-com/BlackEngine/actions/runs/52772792214),
qualification SHA256 `05cfeb094a149db3955c2d1ca9ad36093fdb82028b8e1fabdeb717c2a9d7907e`,
external lock SHA256 `040aa496fbb0fafcf3b74efdf60aa20e122724b660a85da112dd39fecb109c45`.
The test acquired the exact source commit through the branch selector
before tagging; the stable tag now names those unchanged source bytes.
No separate tag-install execution, engine binary, font shaping, bidi,
visible rendering or hardware qualification is claimed.
