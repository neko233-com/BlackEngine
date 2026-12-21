# wang-office

[English](README.md) | 简体中文

纯 Wang 的 OOXML 极简读写库，覆盖 DOCX/XLSX/PPTX，依赖 `wang-archive`。

## 能力
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)` / `XlsxFormulas(hex)`
- 工作簿对象模型：`ParseWorkbook(hex)` -> `Workbook`（`Sheets: List<Sheet>`、`SharedStrings`），`CellAt(wb, sheet, ref)` -> `Cell`（`Ref`、`Row`、`Col`、`Kind`、`Value`、`Formula`、`Style`），支持共享字符串、内联字符串、数值/布尔/错误单元格与样式索引。
- 公式求值：`EvaluateCell(wb, sheet, ref)`、`EvaluateFormula(wb, sheet, formula)`、`XlsxEvaluated(hex)`；支持单元格引用、跨表引用、区域、算术/比较/连接运算符，以及 `SUM`/`AVERAGE`/`MIN`/`MAX`/`COUNT`/`COUNTA`/`IF`/`ABS`/`ROUND`/`LEN`/`UPPER`/`LOWER`/`CONCAT`/`AND`/`OR`/`NOT`，产生 `#DIV/0!`、`#REF!`、`#CIRC!`、`#VALUE!`、`#NAME?` 等错误值。
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `MediaNames(hex)` / `ExtractMedia(hex, partName)`：枚举并提取 `word/media`、`xl/media`、`ppt/media` 内嵌二进制部件。
- `EscapeXml` / `UnescapeXml`、`StrToHex` / `HexToStr`、`IntStr`

边界：支持 UTF-8 OOXML 文本提取、工作簿/工作表/单元格模型、公式求值、公式源码提取与媒体原始字节提取。`ExtractMedia` 只返回媒体原始字节，不负责图片/音视频解码。生成侧使用 DEFLATE 压缩 ZIP parts，读取侧通过 `wang-archive` 支持 stored、DEFLATE、ZIP64 与加密 ZIP。图表/数据透视表/绘图渲染、样式修改及完整写侧对象模型尚未实现。

## 测试
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```

## 资源

- `src/resources/manifest.json`、`template.txt`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateTextResource(text)`
- `tests/resources/sample.txt`（UTF-8 中文）、`sample.tsv`、`sample-slides.txt` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验

## 表格样式与富写出（v0.7.0）
- `XlsxRich(sheetNames, tsvs, headerRows)`：多工作表 xlsx，带加粗/填充表头样式、冻结表头、自动筛选、数值单元格类型与 2 位小数正文数字格式。
- `ParseStyles(hex)`：解析 `xl/styles.xml` 为 `Styles { Fonts, Fills, Xfs }`（字体名/字号/加粗/斜体/颜色、填充 pattern/fg/bg、cellXf 数字格式 id/格式码/对齐/换行/字体/填充）。
- `FormattedCell(wb, styles, sheet, ref)`：按百分比 / 固定小数位 / 千分位格式渲染数值或公式单元格（如 `0.0%` 将 `0.256` 显示为 `25.6%`，`#,##0.00` 显示 `3.50`）。
- `BuiltinNumFmt(id)` 映射内置 SpreadsheetML 格式 id；支持解析自定义 `numFmts`。
