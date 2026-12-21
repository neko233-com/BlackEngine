# wang-utf8

English | [简体中文](README-CN.md)

UTF-8 codepoint encode/decode and validation over hex byte windows, built on `wang-bytes`.

## API

- `CodepointHex(cp) -> string` (empty on invalid/surrogate)
- `DecodeFirst(hex, bytePos) -> Utf8Char` (`Ok`, `CodePoint`, `Bytes`)
- `ValidateHex(hex) -> bool`, `CountRunes(hex) -> int64` (-1 on invalid)
- `FromCodepoints(cps) -> string`

## Dependency example

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
utf8 = { git = "https://github.com/neko233-com/wang-utf8", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Utf8.test.wang
wang test --native tests/Utf8.test.wang
```
