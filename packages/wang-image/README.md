# wang-image

English | [简体中文](README-CN.md)

Image container and dimension probing.

## APIs

- `Inspect` PNG/JPEG/GIF/BMP headers with width, height, bitDepth and alpha flag
- JPEG SOF marker scanning
- `FormatOf`/`Width`/`Height` shortcuts

## Test

```bash
wang test libraries/wang-image/tests/*.test.wang
wang test --native libraries/wang-image/tests/*.test.wang
```
