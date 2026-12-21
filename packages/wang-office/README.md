# wang-office

English | [简体中文](README-CN.md)

Minimal OOXML writer/reader for DOCX, XLSX, PPTX, built on `wang-archive`.

## Features
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)`
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `EscapeXml` / `UnescapeXml`, `StrToHex` / `HexToStr`, `IntStr`

Scope: stored-ZIP text-only packages; no styles/images/formulas; ASCII text only (no UTF-8 yet).

## Test
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```
