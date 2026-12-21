# wang-office

English | [简体中文](README-CN.md)

Minimal OOXML writer/reader for DOCX, XLSX, PPTX, built on `wang-archive`.

## Features
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)` / `XlsxFormulas(hex)`
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `MediaNames(hex)` / `ExtractMedia(hex, partName)` enumerate and extract embedded `word/media`, `xl/media`, and `ppt/media` binary parts.
- `EscapeXml` / `UnescapeXml`, `StrToHex` / `HexToStr`, `IntStr`

Scope: text/formula/media-level OOXML packages with UTF-8 text. `XlsxFormulas` reports formula source text with `sheet!cell` locations but does not calculate formulas; `ExtractMedia` returns raw media bytes but does not decode images/audio/video. Generated packages use DEFLATE-compressed ZIP parts, and the reader supports stored, DEFLATE and ZIP64 entries through `wang-archive`/`wang-deflate`. Styles, charts, pivot tables, formula evaluation, media encoding and the full Office object model are not implemented.

## Test
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```

## Resources

- `src/resources/manifest.json`, `template.txt`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateTextResource(text)`
- `tests/resources/sample.txt` (UTF-8 Chinese), `sample.tsv`, `sample-slides.txt` loaded via `io.read_all`; covered by `tests/Resources.test.wang`
