# wang-ocr

English | [简体中文](README-CN.md)

OCR front-end primitives for Wang, built on `wang-bytes`.

## Features
- `Grayscale(rgbHex, w, h)`, `Invert(grayHex)`
- `Otsu(grayHex)`, `Threshold(grayHex, t)`
- `Components(binHex, w, h, minArea)` (4-connected boxes)
- `SortReadingOrder(boxes)`

Scope: preprocessing/layout only; recognition is pluggable (no built-in model).

## Test
```bash
wang test tests/Ocr.test.wang
wang test --native tests/Ocr.test.wang
```

## Resources

- `src/resources/manifest.json`, `presets.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ParsePresets(text)`, `ValidateImage(rgbHex, w, h)`
- `tests/resources/glyph.rgb.hex` loaded via `io.read_all`; covered by `tests/Resources.test.wang`
