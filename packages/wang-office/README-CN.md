# wang-office

[English](README.md) | 简体中文

纯 Wang 的 OOXML 极简读写库，覆盖 DOCX/XLSX/PPTX，依赖 `wang-archive`。

## 能力
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)`
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `EscapeXml` / `UnescapeXml`、`StrToHex` / `HexToStr`、`IntStr`

边界：stored ZIP 文本级，支持 UTF-8 中文；无样式/图片/公式，不读取压缩 ZIP。

## 测试
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```

## 资源

- `src/resources/manifest.json`、`template.txt`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateTextResource(text)`
- `tests/resources/sample.txt`（UTF-8 中文）、`sample.tsv`、`sample-slides.txt` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验
