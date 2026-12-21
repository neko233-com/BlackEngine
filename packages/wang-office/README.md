# wang-office

English | [简体中文](README-CN.md)

Minimal OOXML writer/reader for DOCX, XLSX, PPTX, built on `wang-archive`.

## Features
- `Docx(text)` / `DocxText(hex)`
- `Xlsx(tsv)` / `XlsxTsv(hex)` / `XlsxFormulas(hex)`
- Workbook object model: `ParseWorkbook(hex)` -> `Workbook` (`Sheets: List<Sheet>`, `SharedStrings`), `CellAt(wb, sheet, ref)` -> `Cell` (`Ref`, `Row`, `Col`, `Kind`, `Value`, `Formula`, `Style`); shared strings, inline strings, numeric/bool/error cells and styles are parsed.
- Formula evaluation: `EvaluateCell(wb, sheet, ref)`, `EvaluateFormula(wb, sheet, formula)`, `XlsxEvaluated(hex)`; supports cell references, cross-sheet references, ranges, arithmetic/comparison/concat operators, `SUM`/`AVERAGE`/`MIN`/`MAX`/`COUNT`/`COUNTA`/`IF`/`ABS`/`ROUND`/`LEN`/`UPPER`/`LOWER`/`CONCAT`/`AND`/`OR`/`NOT` with `#DIV/0!`, `#REF!`, `#CIRC!`, `#VALUE!`, `#NAME?` errors.
- `Pptx(slides)` / `PptxText(hex, slideCount)`
- `MediaNames(hex)` / `ExtractMedia(hex, partName)` enumerate and extract embedded `word/media`, `xl/media`, and `ppt/media` binary parts.
- `EscapeXml` / `UnescapeXml`, `StrToHex` / `HexToStr`, `IntStr`

Scope: UTF-8 OOXML packages with text extraction, workbook/sheet/cell model, formula evaluation, formula-source extraction and raw media part extraction. `ExtractMedia` returns raw media bytes without decoding images/audio/video. Generated packages use DEFLATE-compressed ZIP parts, and the reader supports stored, DEFLATE, ZIP64 and encrypted ZIP entries through `wang-archive`. Chart/pivot/drawing rendering, style mutation and a full write-side object model are not implemented.

## Test
```bash
wang test tests/Office.test.wang
wang test --native tests/Office.test.wang
```

## Resources

- `src/resources/manifest.json`, `template.txt`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateTextResource(text)`
- `tests/resources/sample.txt` (UTF-8 Chinese), `sample.tsv`, `sample-slides.txt` loaded via `io.read_all`; covered by `tests/Resources.test.wang`

## Spreadsheet styles & rich writer (v0.7.0)
- `XlsxRich(sheetNames, tsvs, headerRows)`: multi-sheet xlsx with bold/filled header style, frozen header pane, auto-filter, numeric cell typing and 2-decimal body number format.
- `ParseStyles(hex)`: parses `xl/styles.xml` into `Styles { Fonts, Fills, Xfs }` (fonts name/size/bold/italic/color, fill pattern/fg/bg, cellXf numFmtId/number format/alignment/wrapText/font/fill).
- `FormattedCell(wb, styles, sheet, ref)`: applies percent / fixed decimals / thousands grouping number formats to numeric or formula cells (e.g. `0.0%` turns `0.256` into `25.6%`, `#,##0.00` into `3.50`).
- `BuiltinNumFmt(id)` maps built-in SpreadsheetML format ids; custom `numFmts` are parsed.
