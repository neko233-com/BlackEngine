# wang-levenshtein

English | [简体中文](README-CN.md)

Levenshtein edit distance, similarity permille and Hamming distance in pure Wang.

## API

- `Distance(a, b) -> int64`
- `RatioPermille(a, b) -> int64` (0..1000, `1000` for two empty strings)
- `Hamming(a, b) -> int64` (`-1` when lengths differ)

## Dependency example

```toml
[dependencies]
levenshtein = { git = "https://github.com/neko233-com/wang-levenshtein", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Levenshtein.test.wang
wang test --native tests/Levenshtein.test.wang
```
