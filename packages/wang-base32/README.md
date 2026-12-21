# wang-base32

English | [简体中文](README-CN.md)

RFC 4648 Base32 encode/decode over hex byte windows, built on `wang-bytes`.

## API

- `Encode(hex) -> string` (uppercase, `=` padded)
- `Decode(text) -> Base32Result` (`Ok`, `Error`, `Hex`)

## Dependency example

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
base32 = { git = "https://github.com/neko233-com/wang-base32", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Base32.test.wang
wang test --native tests/Base32.test.wang
```
