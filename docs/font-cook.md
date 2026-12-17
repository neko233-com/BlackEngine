# BEF1 离线项目字库

Windows、PowerShell 7.5+（STA、含 PresentationCore）。无需网络或系统字体安装。引擎自带 [中英文字体](../assets/fonts/README.md)，从 `assets/fonts` 读取完整静态 Noto Sans SC 或 Noto Serif SC 及对应 SIL OFL 1.1，校验原始 SHA-256，直接按文件读取字形，绕开系统同名字体替换。运行端不需要 WPF 或 TTF。

```powershell
$dir = "build/local-font-$([guid]::NewGuid().ToString('N'))"
pwsh -NoProfile -File tools/cook-font.ps1 -Corpus assets/fonts/sample.txt -Family Sans -Size 32 -Ascii -OutDir $dir
pwsh -NoProfile -File tools/test-font-cook.ps1
```

示例 `sample.txt` 可换成项目的本地 UTF-8 语料路径；多个文件在 pwsh 中用 `& ./tools/cook-font.ps1 -Corpus a.txt,b.txt -Family Serif -Size 22 -OutDir build/new-serif`。输出路径必须尚不存在；先在同级临时目录写齐再改名，已有文件不替换。分发整个输出目录：`font.befont`、`font.json`（来源、许可证、度量、SHA-256 和字节数）及对应的 `OFL-Noto*.txt`。不复制原 TTF，不生成修改版字体。哈希不是签名。

输入 1..64 文件、合计 ≤8 MiB，允许每文件开头一个 BOM。忽略 CR、LF、Tab，拒绝其他 C0/C1 控制符、DEL、内嵌 BOM、非法 UTF-8 和无字形码点。按 Unicode 标量去重和排序，保留空格和回退字符 `?`，可选 `-Ascii` 加全套 95 个可打印 ASCII。请用游戏中实际出现的文本，动态玩家输入可能含语料外字符。仅单字形灰度，不做整段排版、连字、字距调整、复杂文字成形或彩色 emoji。不同 Windows 栅格化版本不保证逐字节相同。

## 数据契约

UTF-8 无 BOM、行间单个 LF、无结尾换行。度量列以单个 TAB 分隔，不可 Trim（空格是合法字符）。整数为十进制：

1. `BEF1 size width height lineHeight baseline count`。size 8..96，宽高各 1..4096，行高 1..256，基线 1..行高，字符数 2..16384。
2. 按标量升序的 count 行：`字符 x y w h offsetX offsetY advance`。首列是原字符，非数字编码。图集左上原点，矩形为半开区间，w/h 最大 512，外留透明边。字形贴在当前笔位加 offsetX、**行顶**加 offsetY 处，不再重复加基线。偏移限制 ±256，绘后水平前进 advance（0..256 像素）。空白字形矩形与偏移全零，空格 advance 为正。
3. 余下 height 行各为 width×2 位小写十六进制，每两个字符表示一个覆盖度字节，00 透明，ff 完全着色。行从上到下，像素从左到右。

## 实测

2026-12-12，Windows x64，`build/font-proof-65671c0771664dc083b9992a4f90cb38/`。Sans 32px，95 ASCII 加「世界中文」，99 个字形、100236 字节；语料重排及重复后 SHA-256 一致。Serif 的 11 个字形在 14/22/64px 分别为 4968/9886/52644 字节。测试检查逐字符非空、灰度过渡、矩形无重叠、边界透明、许可完整、无 TTF、错误输入拒绝和禁止覆盖。本工具未修改默认 5×7 ASCII API；实际显示由调用方选择 BEF1 运行时。
