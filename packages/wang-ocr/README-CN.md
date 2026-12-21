# wang-ocr

[English](README.md) | 简体中文

Wang 的 OCR 前端预处理库，依赖 `wang-bytes`。

## 能力
- `Grayscale(rgbHex, w, h)`、`Invert(grayHex)`
- `Otsu(grayHex)`、`Threshold(grayHex, t)`
- `Components(binHex, w, h, minArea)`（4 连通域外接框）
- `SortReadingOrder(boxes)`
- `Components8(binHex, w, h, minArea)`（8 连通域，字形提取用）
- 字形识别：`Glyphs.GlyphBitmap(ch)` / `GlyphTemplate(ch)`（0-9、A-Z 的 5x7 模板）、`NormalizeGlyph(binHex, w, box)`、`ClassifyGlyph(norm)`（汉明距离最近模板）、`RecognizeBoxes(binHex, w, boxes)`、`Recognize(rgbHex, w, h, threshold)`（自动墨色极性、多行与空格分组）

边界：预处理/版面分割 + 内置 5x7 拉丁/数字点阵模板分类器，适用于干净、轴向字形；手写、任意字体、中文与场景文字需接外部模型/引擎；`Recognize` 仅输出大写 A-Z/0-9 与空白/换行。

## 测试
```bash
wang test tests/Ocr.test.wang
wang test --native tests/Ocr.test.wang
```

## 资源

- `src/resources/manifest.json`、`presets.json`；`src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`ParsePresets(text)`、`ValidateImage(rgbHex, w, h)`
- `tests/resources/glyph.rgb.hex` 通过 `io.read_all` 加载，由 `tests/Resources.test.wang` 校验
