# wang-levenshtein

[English](README.md) | 简体中文

纯 Wang 编辑距离库：Levenshtein 距离、千分比相似度、Hamming 距离。

## API

- `Distance(a, b) -> int64`
- `RatioPermille(a, b) -> int64`（0..1000，两个空串为 `1000`）
- `Hamming(a, b) -> int64`（长度不同返回 `-1`）

## 依赖示例

```toml
[dependencies]
levenshtein = { git = "https://github.com/neko233-com/wang-levenshtein", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Levenshtein.test.wang
wang test --native tests/Levenshtein.test.wang
```
