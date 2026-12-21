# wang-varint

English | [简体中文](README-CN.md)

LEB128 unsigned varint and ZigZag signed varint over hex byte windows, built on `wang-bytes`.

## API

- `EncodeUnsigned(v) -> string`, `DecodeUnsigned(hex, bytePos) -> VarintResult` (`Ok`, `Value`, `Next`, `Error`)
- `ZigZagEncode(v) -> int64`, `ZigZagDecode(v) -> int64`
- `EncodeSigned(v) -> string`, `DecodeSigned(hex, bytePos) -> VarintResult`

## Dependency example

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
varint = { git = "https://github.com/neko233-com/wang-varint", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Varint.test.wang
wang test --native tests/Varint.test.wang
```
