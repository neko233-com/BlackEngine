# wang-office

English | [简体中文](README-CN.md)

Minimal OOXML writer/reader for DOCX, XLSX, PPTX, built on `wang-archive`.

## Features
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)`
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `EscapeXml` / `UnescapeXml`, `StrToHex` / `HexToStr`, `IntStr`

Scope: text-level OOXML packages with UTF-8 text. Generated packages use DEFLATE-compressed ZIP parts, and the reader supports both stored and DEFLATE entries through `wang-archive`/`wang-deflate`. Styles, images, formulas and full Office object models are not implemented.

## Test
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```

## Resources

- `src/resources/manifest.json`, `template.txt`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateTextResource(text)`
- `tests/resources/sample.txt` (UTF-8 Chinese), `sample.tsv`, `sample-slides.txt` loaded via `io.read_all`; covered by `tests/Resources.test.wang`
