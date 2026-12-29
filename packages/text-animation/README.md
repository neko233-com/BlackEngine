# Text Animation Component · 文字动画组件

`blackengine-text-animation` 是可选的纯 Wang 包。适合对白、任务提示和战斗文字。包入口 [src/Lib.wang](src/Lib.wang) 没有引擎、窗口、字体或时钟依赖，其他宿主可直接用本地路径依赖。在与 `text-animation` 并列的工程中，给 `wang.toml` 添加以下条目。

```toml
[dependencies]
ta = { path = "../text-animation" }
```

```wang
import ta;
@Version("1")

fn main(){
    const c=ta.create();
    Assert(ta.register(c,"lift",101));
    Assert(ta.typewriter(c,3));
    Assert(ta.set_text(c,"你好，[wave amp=6][lift height=4]世界[/lift][/wave]！"));
    ta.sample(c,12);
    var i:int32=0;
    while(i<c.calls.Len()){
        const call=c.calls.Get(i);i+=1;
        if(call.active && call.effectId==101){
            const g=c.glyphs.Get(call.index);
            g.dy-=ta.param(call,"height",2);
        }
    }
}
```

## 每帧使用

1. 文字变化时调用 `set_text` 解析带标签内容。显示玩家输入时用 `set_plain`，方括号按原文显示。成功后从 0 tick 开始，保留当前打字速度和注册表。失败返回 `false`，读取 `c.error`，之前的文本、时间和姿态仍有效。
2. 使用全部 `c.glyphs` 的 `text` 一次性测量并排版，保留尚未显示的簇所占位置。每帧传入绝对整数时间 `sample(c,tick)`，限定在 0 至 10¹²。可向前、向后或重复采样。采样原地重置姿态，复用字簇与扩展调用记录。
3. 按顺序处理 `c.calls` 中 `active` 的记录，随后绘制 `visible` 的字簇。将 `dx`、`dy` 加到原始锚点，向右、向下为正。以字簇中心缩放，`scale=1000` 表示原尺寸。`rgb` 默认白色，`alpha` 范围 0–255。只修改姿态字段，把标签、参数、索引和时间当作只读数据。
4. `typewriter(c,step)` 设定全局间隔，默认 0。第一簇在 0 tick 出现，当前簇的间隔决定下一簇何时出现，空格也计数。`shown` 为已出现簇数，`revealEnd` 为最后一簇出现的时刻。`complete` 表示全部揭示，最后一簇的淡入、弹跳仍可能继续。`skip(c)` 立即揭示并结束淡入和弹跳，保持波浪和抖动。`restart(c)` 取消跳过并回到 0 tick。

## 标签

用 `[wave]局部[/wave]` 形式，参数以空格分隔。`[[` 输出一个左方括号。可嵌套，偏移叠加，透明度相乘，内层颜色和局部打字速度优先。

| 标签与默认值 | 作用及范围 |
| --- | --- |
| `[type step=2]` | 每簇间隔 0–1000000 tick，0 表示同时出现 |
| `[wave amp=4 period=32 step=2]` | 整数抛物线半波，step 为相邻簇相位差，单位 tick |
| `[shake amp=2 period=3 seed=0]` | 每隔 period tick 更新一次，按种子、全局簇索引和时刻确定两个轴的偏移 |
| `[fade duration=12]` | 从单簇出现时开始线性淡入 |
| `[bounce amp=8 duration=12]` | 每簇出现后上弹再回落，最高点缩放到 125% |
| `[color rgb=#55ccff]` | 必填六位十六进制或 0–16777215 的十进制 RGB |

`amp` 为 0–4096 的布局单位，`period` 与 `duration` 为 1–1000000 tick，`step` 为 0–1000000 tick，种子为非负整数。所有数值均为整数，十进制最多八位数字。未知标签、错误闭合、重复参数、未知内置参数和越界值都会被拒绝。

## 自定义效果

`register(c,name,id)` 使用业务指定的正整数 ID，跨组件保持同一约定即可。名称和参数名用小写英文字母开头，只包含小写字母、数字和下划线，最多 32 个字符。名称或 ID 冲突、内置标签重名均返回 `false`。自定义参数支持带负号的十进制整数，由宿主校验业务范围。

每个自定义标签按打开顺序生成一组记录，组内按簇索引递增。`call.index` 是全局索引，`local` 是标签内零基索引，`count` 为该组簇数。`tick` 是当前绝对时间，`age` 是相对原计划揭示时刻的非负时间。跳过时若要让自定义效果直接进入终态，可读取 `c.skipped`。在每次 `sample` 后执行扩展，使用 `param(call,name,fallback)` 读取参数。示例 [Sheet.wang](examples/Sheet.wang) 实现了交替上下移动的 `zigzag`。

单次输入最多 8192 个 Unicode 标量，含标签。最多嵌套 16 层，每个标签最多 16 个参数。组件将常用组合音标、变体选择符、肤色修饰符、ZWJ 序列、成对区域指示符和 CRLF 合并，禁止标签切断这些簇。完整 Unicode 字素分割、复杂文字塑形、双向布局和字体回退仍需宿主提供。示例的 BlackEngine 5×7 字体仅覆盖 ASCII，中文分簇由测试验证。

## 本地复验

从 BlackEngine 根目录在 pwsh 7.7+ 执行。示例离屏绘制三帧，不打开窗口。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$test='packages/text-animation/tests/Component.test.wang'
Invoke-BeProcess $w @('test',$test) 180 -SlotWaitSeconds 30
Invoke-BeProcess $w @('test',$test,'--native') 180 -SlotWaitSeconds 30
$shots=(New-Item -ItemType Directory -Force build/shots).FullName
$cache=New-BeRunCache
Push-Location packages/text-animation
try {
    $out=$cache.FullName
    Invoke-BeProcess $w @('build-bin','examples/Sheet.wang','--backend','native','--no-plugins','-o',$out) 240 -SlotWaitSeconds 30
    Set-Location $shots
    Invoke-BeProcess "$out/blackengine-text-animation.exe" @() 60 -SlotWaitSeconds 30
} finally {
    Pop-Location
    Close-BeRunCache $cache
}
```

当前 Windows 原生示例输出 `build/shots/text-animation.png`，640×344，`frame_hash=2781354463229811`。
