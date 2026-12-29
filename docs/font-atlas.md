# BEF1 游戏 UI 位图字体

`src/ui/font_atlas.wang` 为纯 Wang 运行时，使用离线生成的灰度图集，而不是把非 ASCII 字符交给原有 5×7 接口。它不加载系统字库，不下载资源，不执行工程代码。旧版 `text.wang`、`batch.wang` 的 ASCII 接口不变。

## 生成与绘制

用包含游戏中实际字符串的 UTF-8 语料进行子集烘焙。示例目录必须是新目录：

```powershell
pwsh -STA -NoProfile -File tools/cook-font.ps1 -Corpus build/ui-text.txt -OutDir build/ui-font -Family Sans -Size 32 -Ascii
```

一起分发字体许可。字体名、烘焙参数和源摘要见生成的 font.json；BEF1 只携带渲染数据。由工程负责把 font.befont 作为受信任的 UTF-8 文本读入，并在切换资源时校验来源。不要每帧重新加载。相对 import 按调用文件位置调整：

```wang
import "../src/ui/font_atlas.wang" as font;
import "../src/core/image.wang" as image;
@Version("1")
fn label(text: string, target: image.Image) {
    const face = font.load(text);
    Assert(face.valid);
    const run = font.layout(face, "Hello 世界中文!", 720);
    const drawn = font.draw(face, run, target, 24, 12, 0xffeedd);
    AssertEq(drawn, run.glyphs.Len());
}
```

- `load(source: string) -> Face`：失败返回 valid=false 和简短 error，不返回半个有效字体。成功可读 size、width、height、line_height、baseline、glyphs。不要修改内部列表、映射和度量。
- `layout(face,text,max_width) -> Run`：结果 width、height 为逻辑测量，lines 为行数，missing 为替换标量数。行左上角为原点，x 向右，y 向下。按 advance 前进，不是字形墨迹边界；负偏移与悬垂可超出逻辑宽度。空格推进不画，Tab 等效 4 个空格，CRLF / CR / LF 换行。缺字替换为同一图集的问号。0 不折行；正数按标量折行，单字过宽仍放在本行。空串、超过 65536 个标量、负宽度或无效字体返回空 Run。
- `draw(face,run,img,x,y,rgb) -> int64`：按 0..255 覆盖率调用 image.blend，裁剪到目标图像。成功返回非空字形数，含屏幕外字形；不是写入像素计数。使用创建该 Run 的同一个 Face。颜色为 0..0xffffff 的 RGB。
- `row(face,y) -> List<int64>`：按 y 从 0 至 height−1，将每行元素作为 unsigned byte 送入 R8 纹理，保持第一行为上侧（v=0），建议 clamp；越界返回空。
- `quads(face,run,x,y) -> List<float64>`：每 8 项为 [像素左,像素上,宽,高,u0,v0,u1,v1]。按顺序构造两三角形并以纹理红通道作为覆盖率。调用方负责颜色、透明混合、过滤、裁剪、纹理寿命和提交；此处没有改动各原生玩家着色器或自动打包流程。

## 文件约束

UTF-8 无 BOM，LF 分行，无尾换行，字段为单个 Tab 分隔。头为 BEF1、字号 8..96、宽/高 1..4096、行高 1..256、基线 1..行高、字形数 2..16384。每个字形一行：单个标量、x、y、w、h、dx、dy、advance；按 Unicode 严格递增，排除 C0 和 DEL，矩形不得超出图集且宽高不超过 512，偏移 −256..256 相对行左上角，advance 0..256。空字形除 advance 外的度量置 0。必须有可见问号和非零 advance 的空格。最后 height 行，每行 width×2 个小写十六进制字符，像素 00..ff。解析之前调用方也应限制文件字节数。

本接口不是字体塑形器：不实现连字、字偶距、组合标记定位、双向文本、单词断行、自动多字体切换、彩色 emoji 或 SDF。需要显示的字符必须纳入语料。按字号烘焙，缩放仍是位图效果。表现模块用内置 Ptr.ToCstr 读取短字符串的 UTF-8 字节并释放，不调用平台 FFI。只验证 Windows 本机解释器和原生 AOT。

## 证据

`wang test tests/font_atlas.test.wang -j 1 -v` 与加 `--native` 各通过 3 项。含中英文、非 BMP、空白、换行、未收录字符、非法输入、透明混合、负偏移和裁剪；固定帧哈希 3184349296114623。另用本地 `build/fonts-probe/cooked.test.wang` 读取实际烘焙的 `Hello 世界中文!`，Sans 223×47、Serif 462×92，两端软件图像哈希分别为 4828541544769901 和 −4433908269158989。此数值对应特定字号及语料，不作为不同字体版本之间的通用基准。
