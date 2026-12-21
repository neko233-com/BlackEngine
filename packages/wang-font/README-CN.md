# wang-font

[English](README.md) | 简体中文

TTF/OTF sfnt 表目录解析。

## API

- `Parse` 支持 TTF、OTF、TTC 签名
- 读取 `head`（unitsPerEm、indexToLocFormat）、`hhea`（ascender/descender/lineGap/numHMetrics）与 `maxp`（numGlyphs）
- Hex 输入 API

## 测试

```bash
wang test libraries/wang-font/tests/*.test.wang
wang test --native libraries/wang-font/tests/*.test.wang
```
