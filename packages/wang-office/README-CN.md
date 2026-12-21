# wang-office

[English](README.md) | 简体中文

纯 Wang 的 OOXML 极简读写库，覆盖 DOCX/XLSX/PPTX，依赖 `wang-archive`。

## 能力
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)`
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `EscapeXml` / `UnescapeXml`、`StrToHex` / `HexToStr`、`IntStr`

边界：stored ZIP 文本级；无样式/图片/公式；文本目前仅 ASCII（尚未支持 UTF-8）。

## 测试
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```
