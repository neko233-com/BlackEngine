# wang-office

[English](README.md) | 简体中文

纯 Wang 的 OOXML 极简读写库，覆盖 DOCX/XLSX/PPTX，依赖 `wang-archive`。

## 能力
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)` / `XlsxFormulas(hex)`
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `MediaNames(hex)` / `ExtractMedia(hex, partName)`：枚举并提取 `word/media`、`xl/media`、`ppt/media` 内嵌二进制部件。
- `EscapeXml` / `UnescapeXml`、`StrToHex` / `HexToStr`、`IntStr`

边界：文本、公式源码与媒体部件级 OOXML，支持 UTF-8 中文。`XlsxFormulas` 输出 `sheet!cell` 定位和公式文本，但不做公式计算；`ExtractMedia` 只返回媒体原始字节，不负责图片/音视频解码。生成侧使用 DEFLATE 压缩 ZIP parts，读取侧通过 `wang-archive`/`wang-deflate` 支持 stored、DEFLATE 与 ZIP64。样式、图表、数据透视表、公式求值、媒体编码和完整 Office 对象模型仍未实现。

## 测试
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```

## 资源

- `src/resources/manifest.json`、`template.txt`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ValidateTextResource(text)`
- `tests/resources/sample.txt`（UTF-8 中文）、`sample.tsv`、`sample-slides.txt` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验
