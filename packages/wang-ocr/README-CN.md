# wang-ocr

[English](README.md) | 简体中文

Wang 的 OCR 前端预处理库，依赖 `wang-bytes`。

## 能力
- `Grayscale(rgbHex, w, h)`、`Invert(grayHex)`
- `Otsu(grayHex)`、`Threshold(grayHex, t)`
- `Components(binHex, w, h, minArea)`（4 连通域外接框）
- `SortReadingOrder(boxes)`

边界：仅预处理与版面分割；识别层可插拔，不内置模型。

## 测试
```bash
wang test tests/Ocr.test.wang
wang test --native tests/Ocr.test.wang
```

## 资源

- `src/resources/manifest.json`、`presets.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ParsePresets(text)`、`ValidateImage(rgbHex, w, h)`
- `tests/resources/glyph.rgb.hex` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验
