# 原生动态 TTF/OTF 字体与热加载

## 先给标题加描边和阴影

在画布设计器中选中 Label，进入「描边与投影」。点击「标题」「按钮」或「柔和」即可预览效果。两组开关独立，颜色支持色块和六位 RGB。宽度、横纵偏移、模糊和不透明度可直接输入或步进修改。「清除」只移除效果，保留行高和混排文字。排版页可以切换轮廓与 SDF，调整字距、行高、字偶距、连字、对齐和换行。使用「重载字库」检查项目字体文件，替换失败时保留当前画面和草稿。

运行时使用同一份画布。以下示例用项目中已有的 `title` 标签，`body` 是画布文本，`language` 来自宿主。空清单使用游戏资源目录中的 `assets/fonts/NotoSansSC-Regular.ttf` 与 `NotoSerifSC-Regular.ttf`。只需随游戏提供会实际用到的字体及相应许可。字体按需读取，无需提前收集字形或生成图集。

```wang
import "../src/ui/UiDocument.wang" as screen;
const doc=screen.OpenProject(body,Bytes.New(0),language);
Assert(doc.error=="");
Assert(doc.Effect("title","title"));
Assert(doc.Draw(img));
```

也可以只改一个效果。下列操作不改变另一种效果或任何分段字体。传入 0 宽度或 0 不透明度可单独关闭。

```wang
doc.Stroke("title",2,0x142034);
doc.Shadow("title",1,3,3,0x081325,160);
doc.Effect("title","clear");
```

Agent 在同一条编辑操作中使用具名属性。先 `be ui inspect FILE.canvas`，再用 `be ui apply FILE.canvas edits.json --expect REVISION` 原地提交，也可以 `be ui patch FILE.canvas edits.json NEW.canvas` 输出新文件。

```json
[
  {"target":"title","effect":"title","strokeWidth":2,"strokeColor":"142034","shadowAlpha":180},
  {"target":"caption","effect":"soft","shadowX":1,"shadowY":2,"shadowBlur":3,"shadowColor":"081325"}
]
```

## 项目字库与按需读取

在存在 assets 目录的项目运行 `be ui fonts Game --init`，创建 `Game/assets/fonts/ui.fonts.json`。已有同名文件时会拒绝覆盖。运行 `be ui fonts Game` 查看可用字族、样式和回退顺序。列出字库不会读取字体文件。以下清单中示例文件名换成自己的字体，放到项目的 `assets/fonts/` 下。

```json
{
  "format":"be.fonts/1",
  "faces":[
    {"name":"region","path":"assets/fonts/Latin.otf",
     "locales":{"zh-CN":"assets/fonts/SC.ttf","zh-TW":"assets/fonts/TC.ttf","ja":"assets/fonts/JP.ttf"}}
  ],
  "fallback":"sans",
  "styles":[
    {"name":"hero","spec":"region,42,center,fit,1,0,1,1","mode":"sdf","effect":"title"},
    {"name":"dialogue","spec":"region|sans,20,left,wrap,0,32,1,1","effect":"soft"}
  ]
}
```

控件只需选择 `hero` 或 `dialogue`。同一份清单可以直接作为 `OpenProject` 的第二个参数传入。每个标签优先查自己的字族栈，只有缺失字形才尝试后续字族和全局 fallback。隐藏、完全裁掉或空白字符串的标签不会加载新字体。语言切换会清掉按需持有的字库和派生缓存，下一次绘制按新语言加载。用 `Book.Register` 手工常驻的字体会继续保留。单个 Renderer 用于同一活动语言的多份文档，同时展示不同语言建议分别持有 Renderer。

字体映射优先使用明确地区，然后回退到语言和默认路径。简繁中文沿用引擎的 zh-CN、zh-TW 规范。译文文件可在原有英文、简体和繁体字段之外增加 `translations`。例如以下配置在 fr-CA 下显示 Recruter。

```json
{"format":"be.ui/1","layers":[
  {"target":"caption","en":"Recruit","zh-CN":"加入队伍","zh-TW":"加入隊伍","translations":{"fr":"Recruter","ja":"加入する"}}
]}
```

四段规格依次为字族栈、字号、对齐和溢出策略。可选的后四段依次为字距、行高、GPOS 字偶距开关和 GSUB 连字开关。字距为 −32 到 128 像素，行高为 0 到 512 像素，0 使用自动度量。内联样式前加 `sdf:` 选择 SDF。样式库用 `mode` 字段。普通小字可用 outline，频繁变动字号的计数器和放大的标题可用 sdf。

## UI、场景文字与检查

- `doc.Draw(img)` 绘制屏幕 UI。`doc.Project(frame)` 将相同的多行、混排、描边和阴影投影到场景。含 Label 的画布默认平滑采样，仍用原始像素计算深度和命中。颜色键和独立透明度蒙版保持精确采样。
- `doc.Solid("title",0.01,0.045)` 从当前语言的文字生成带孔洞、前后面及侧壁的实体网格。两个数字分别是每像素世界单位和挤出厚度。检查返回值的 error 后，用 mesh 创建场景实体。该路径保留基础字族栈、字距、对齐与显式换行，使用场景材质和灯光，不烘焙 UI 颜色分段、二维描边投影、自动换行或省略号。
- 多份文档通过 `UiDocument.Shared(asset,renderer)` 复用同一个 TextRenderer。虚拟列表调用 `view.UseRenderer(renderer,style)`。归档或流式资源宿主可实现 `Typography.Source.Fetch`，用 `renderer.Mount` 绑定。调用 `renderer.ReleaseManaged()` 可在卸载场景时清掉托管字体、标签缓存与 SDF 图集。
- `Book.LimitBytes` 限制按需字体的源数据字节数，默认合计 128 MiB，文件入口单个最大 32 MiB。`DynamicFont.Budget` 限制最近使用的位图数量和覆盖像素，总量超限时最多允许单个超大字形单独占用。轮廓与位图分别淘汰。SDF 图集按行增长，默认边长上限 2048，空图集不分配纹理。`Renderer.Budget` 设定完整标签的数量和像素预算，默认 128 个、合计 2,097,152 像素。

```text
be ui font-check Game/assets/Gear.canvas --profile strings.json --languages en,zh-CN,zh-TW,fr-CA --scale 125 --strict
be ui render Game/assets/Gear.canvas flat.png --mode sdf
be ui render Game/assets/Gear.canvas world.png --world --profile strings.json --lang fr-CA
be ui render Game/assets/Gear.canvas solid.png --mesh title
be ui verify-fonts
```

检查报告列出每个可见标签的实际字号、行数、回退字形数、缺失字符和溢出。严格模式在缺字或溢出时返回非零。sourceBytes 是当前托管字体的源文件字节数，labelBytes 是缓存标签的 RGBA 字节数，sdfBytes 是图集字节数。以上数值不包括整个进程的内存、网格和其它引擎数据。SDF 目前由 CPU 生成并采样到透明贴图。复杂文字的完整双向排版、上下文塑形、彩色 Emoji 和可变字体轴仍有限制。

现有 `Text.wang`（5×7 ASCII 点阵）与 `FontAtlas.wang`（BEF1 预烘焙图集）保持不变。本模块不依赖预生成图集：直接从运行时 TrueType (`glyf`) 或 OpenType CFF (`CFF `) 字节解析轮廓、按需反走样光栅化并缓存字形，支持按区域/语言解析字体栈与事务式热替换。对应 TMP 的动态字体优势（任意字号清晰、不预烘焙静态图集），但实现为纯 Wang 运行时。

## 1. `src/ui/DynamicFont.wang`

```wang
import "../src/ui/DynamicFont.wang" as dyn;
import "../src/core/Image.wang" as image;
@Version("1")

fn main() {
    const f = dyn.DynamicFontLoad("assets/fonts/NotoSansSC-Regular.ttf");
    Assert(f.valid);
    const img = image.ImageNew(256, 96);
    const run = dyn.DynamicFontLayout(f, "A中 你好\nHello 世界", 40, 240);
    dyn.DynamicFontDrawAt(f, run, 40, img, 4, 4, 16777215);
}
```

- 加载：`DynamicFontLoad(path)`（`fs.read_byte_buf` 原始字节，不展开 hex）与 `DynamicFontLoadBytes(data)`；校验 `head/hhea/hmtx/maxp/cmap`、表范围与关键值，失败返回 `valid=false` 与 `error`。支持 TrueType `0x00010000`/`true`/`typ1`（需 `loca`+`glyf`）与 OpenType `OTTO` CFF1 (`CFF `)；`CFF2` 返回 `cff2_outlines_unsupported`。`DynamicFontIsCff(f)` 区分轮廓来源。
- cmap：format 4 与 format 12，按平台/编码优先级选取（format12 的 U+0000–FFFF 与增补平面、format4 BMP）；二分段查找。
- 轮廓（glyf）：`loca` short/long、`glyf` 简单字形（重复 flag、短/长向量）与复合字形（XY 偏移、F2Dot14 缩放/2×2 矩阵、嵌套上限 8）；空字形（空格）返回 `valid=true` 但无点，缺失字符 glyph 0 返回 `valid=false`。
- 轮廓（CFF1）：解析 Header、Name/Top DICT/String/Global Subr INDEX、CharStrings INDEX、Private DICT 与 Local Subrs；支持 CID 的 FDArray/FDSelect(format 0/3) 逐 FD 选择本地子程序。Type 2 charstring 支持 `r/h/v moveto`、`rlineto`、`hlineto`、`vlineto`、`rrcurveto`、`hhcurveto`、`vvcurveto`、`hvcurveto`、`vhcurveto`、`rcurveline`、`rlinecurve`、`hflex`/`flex`/`hflex1`/`flex1`、`callsubr`/`callgsubr`（含 bias）/`return`、stem/hintmask/cntrmask、`endchar` 与常用算术操作；三次贝塞尔按 8 段二次曲线转换后复用同一光栅器。STIXGeneral.otf（3302 字形）`A` 轮廓 127 点/2 轮廓/bbox `0,0,707,674`，与 `hb-shape` 的 gid/advance 一致。
- 光栅化：`DynamicFontBitmap(f, ch, size)` 在 `4..512` 像素按字号缩放，二次曲线细分、非零环绕填充、每像素 8 子行垂直采样得到抗锯齿 alpha（0–255）；结果按 glyph+size 缓存在字体对象内。`DynamicBitmapHash` 提供确定性覆盖哈希。
- 排版/绘制：`DynamicFontLayout(f, text, size, maxWidth)` 处理 `\n`/`\r\n`、`\t`（4 空格）、最大宽度换行、缺失字符替换为 `?` 并计数；先按默认 `liga`/`rlig` 做 GSUB 连字替换，再对相邻单字符在同一行内应用 GPOS 字距（`DynamicFontKerningGidPx`）后决定换行/落位。连字 `DynamicPlaced.ch` 保存输入簇（如 `fi`/`ffi`），`glyphId` 为实际连字字形；`DynamicFontDrawAt(f, run, size, img, x, y, rgb)` 按 `glyphId` 取缓存位图并按 alpha 混合，返回绘制字形数；`DynamicFontDrawText` 组合排版与绘制。`DynamicFontAscent/LineHeight/AdvancePx/AdvanceGidPx/Checksum/Bytes/Error` 提供度量。
- GPOS 字距：加载时从 `GPOS` 的 `kern` Feature 解析 LookupList，支持 PairPos format 1（PairSet + Coverage 1/2）与 format 2（ClassDef 1/2 类矩阵）以及 Extension lookup type 9 包装的 PairPos；应用双方 ValueRecord 的 `xAdvance`（`0x0004`）之和。`DynamicFontKerning(f,leftCh,rightCh)` / `DynamicFontKerningGid(f,leftGid,rightGid)` 返回字体单位调整并按 glyph pair 缓存在字体对象；`DynamicFontKerningPx` / `DynamicFontKerningGidPx` 对称四舍五入到像素；`DynamicFontHasKerning(f)`、`DynamicFontKerningLookupCount(f)` 提供诊断。Noto Sans SC `AV=-18`、`To=-76`，Noto Serif SC `AV=-118`，STIX General `AV=-83`，与 `hb-shape` 对照一致。
- GSUB 连字：加载时从 `GSUB` 的 `liga`/`rlig` Feature 收集 lookup type 4 与 Extension type 7；`DynamicFontMatchLigature(f,firstGid,nextGids)->LigatureMatch` 按字体表顺序匹配 LigatureSubst format 1（Coverage 1/2、LigatureSet、最多 16 个组件），布局前向最多探测 15 个后续字形。Noto Sans SC `fi=29617`、`ffi=29619`，Noto Serif SC `fi=29642`、`ffl=29645`，STIX General `fi=2302`，与 `hb-shape` 一致；`DynamicFontHasLigatures(f)`、`DynamicFontLigatureLookupCount(f)` 提供诊断。`DynamicFontBitmapGid(f,gid,size)` 直接按 glyph id 光栅化/命中缓存，`DynamicFontAdvanceGidPx` 提供字形推进。
- 无全局可变状态；字体对象显式传参。真实字体（Noto Sans/Serif SC 约 10–14 MB、STIXGeneral.otf 约 360 KB）解析耗时由解释器/native 分别测；缓存避免重复光栅化。

## 2. `src/ui/FontHotLoader.wang`

```wang
import "../src/ui/FontHotLoader.wang" as store;
const s = store.FontStoreNew();
store.FontStoreLoad(s, "sans", "assets/fonts/NotoSansSC-Regular.ttf", 1);
store.FontStoreLoad(s, "serif", "assets/fonts/NotoSerifSC-Regular.ttf", 1);
const keys: List<string> = List.New(); keys.Push("serif");
store.FontStoreBind(s, "zh-Hant-TW", keys);
store.FontStoreDrawText(s, "zh-Hant-TW", "A中", 48, img, 4, 4, 0, 16777215);
```

- `FontStore` 持有已加载字体 `Map<key, FontFaceRecord>`、顺序表、locale→key 栈、默认 key、修订号与错误计数。
- 事务式加载：`FontStoreLoad(store,key,path,revision)` 先读字节、解析校验，成功才替换；同 key 必须 `revision` 严格递增，否则 `stale_revision` 保留旧字体。`FontStoreLoadChecked` 额外校验期望 checksum（不匹配 `checksum_mismatch`），失败不改变旧状态。checksum 逐字节覆盖完整字体文件（不做抽样），任一字节变化都会改变校验值；错误计入 `FontStoreErrorCount`/`FontStoreError`。
- 字面栈：`FontStoreBind(store, locale, keys)` 绑定有序回退键；`FontStoreStackFor` 先查规范化 locale，再逐级父 locale（如 `zh-hant-tw → zh-hant → zh`），再落默认 key。`FontStoreResolvedKey` 在该栈逐键检查字形覆盖（`DynamicFontGlyphIndex > 0`），最后扫描全部已注册字体兜底；`FontStoreResolve` 直接返回命中字体。
- 单字符/整段绘制：`FontStoreDrawChar`、`FontStoreDrawText` 按字（含 CJK）逐字符跨字体回退；未知字符落 `?`。`FontStoreDrawText` 在相邻字符解析为同一字体时应用该字体的 GSUB 连字与 GPOS 字距，换行/换字体/缺字不跨接；绘制按实际 glyph id 取位图。
- locale 规范化 `FontStoreLocale("zh_Hant_TW") == "zh-hant-tw"`，纯 ASCII 小写 + 连字符。
- 查询：`FontStoreCount/KeyAt/Has/Face/Path/Revision/Checksum/Bytes/RevisionAll/DefaultKey/SetDefault/Summary/ResetCounters`。

## 3. 与 `blackengine-i18n` 字体描述符协作

`packages/i18n` 的 `FontBook` 维护字体描述符（key/path/family/script/weight/revision）与 locale+script→key 绑定、按 Unicode 脚本解析字符字体栈（`FontResolve` / `FontResolveChar` / `ScriptOfChar`）。它不做文件 I/O 或 TTF 解析。宿主把 `FontResolveChar` 返回的字体栈中首项 `face.path` 交给 `FontStoreLoad`，即获得「i18n 选字体 → 动态 TTF 加载/热替换 → 渲染」链路；`tests/DynamicFont.test.wang` 覆盖该组合。

热更新协议由包内 `FontLoad` / `FontLoadChecked` 承载描述符版本与校验，文件层替换由 `FontStoreLoad` / `FontStoreLoadChecked` 事务执行。


## 3.1 宿主接线（Player / Editor）

- **Player**（`src/Player.wang`）：`Surface` 内嵌 `fonts: FontStore`、规范化 `locale`（默认 `en-us`）与 `textLayers`；新增 `PlayerOpenSized(w,h)`、`PlayerFontStore(surface)`、`PlayerLoadFont(...)` / `PlayerLoadFontChecked(...)`、`PlayerBindLocale(...)`、`PlayerSetLocale(...)`、`PlayerLocale(...)`、`PlayerAddText(...)`、`PlayerClearText(...)`、`PlayerTextCount(...)`、`PlayerDrawText(...)`。`PlayerDraw` 在渲染场景后绘制文本层；无字体/文本层时帧哈希不变，失败/陈旧热更保留旧字体与旧画面。
- **Editor**（`src/editor/Editor.wang`）：`EditorState` 增加同一套 `fonts` / `locale` / `text_layers`；新增 `EditorFontStore`、`EditorLoadFont`、`EditorLoadFontChecked`、`EditorBindLocale`、`EditorSetLocale`、`EditorLocale`、`EditorAddText`、`EditorClearText`、`EditorTextCount`、`EditorDrawTextLayers`。`EditorRender` 在面板绘制后叠加文本层；`EditorAddText` 空串/字号越界/负宽度返回 `-1` 不追加。旧 5×7 面板标签保持原样。
- 宿主测试 `tests/FontHostWiring.test.wang` 2 项（native 约 2.4s，VM 见验收）：真实 Noto Sans SC 经 Player/Editor 宿主加载、locale 规范化/绑定、洋红覆盖层像素计数、清层恢复基线、stale/missing 热更回滚、revision 2 成功替换。i18n `FontBook` 仍由游戏/工程层解析后把 `FontFace.path` 交给 `PlayerLoadFont`/`EditorLoadFont`。

## 4. 验收与边界

```powershell
wang test tests/DynamicFont.test.wang -j 1
wang test tests/DynamicFont.test.wang -j 1 --native
```

- `tests/DynamicFont.test.wang` 9 项、`tests/FontHostWiring.test.wang` 2 项（Player/Editor 宿主接线）：真实 Noto Sans/Serif SC TTF、STIX General OTF (CFF1) 解析与字形映射、清晰抗锯齿与确定性绘制、换行/缺字/tab、区域字体栈、坏/旧/缺文件热更回滚、i18n FontBook→FontStore 组合、GPOS 字距（Noto Sans `AV=-18`/`To=-76`、Noto Serif `AV=-118`、STIX `AV=-83`、布局/像素/Store 对照）、GSUB 连字（Noto Sans `fi=29617`/`ffi=29619`、Noto Serif `fi=29642`/`ffl=29645`、STIX `fi=2302`、换行不连字、glyphId 绘制与 Store 输出一致）、CFF 三次曲线转二次光栅/子程序/CID 路径/PNG 输出；VM 与 native 通过（VM 因解释器光栅较慢，native 约数秒）。
- 已知边界：支持 `glyf` 与 CFF1 (`CFF `)；CFF2 (`CFF2`) 显式 `cff2_outlines_unsupported`。未实现 `seac` 旧式重音合成；GPOS 仅实现横向 `kern` Feature 的 PairPos（未实现 mark 定位、上下文/链式定位、RTL/BiDi）；GSUB 仅实现默认 `liga`/`rlig` 的 LigatureSubst type 4 / Extension type 7（未实现上下文/链式/单替换/多替换、连字跨缺失字符或 `t`/换行）；无彩色表（COLR/CPAL）、可变字体轴；不支持 EBDT/EBLC 位图字形。
- 未验证：真 GPU 文本图集上传、Windows/macOS/移动端/Web 原生宿主（编辑器/Player 纯 Wang 宿主层已接线，外部窗口/GPU 后台上传未接）；`fs.read_byte_buf` 在非本机宿主路径上的大字体读取耗时。
- 旧 `Text.wang` 5×7 点阵与 BEF1 图集路径保持原契约，测试未改动。
