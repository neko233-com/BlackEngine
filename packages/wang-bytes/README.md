# wang-bytes

English | [简体中文](README-CN.md)

Reusable pure Wang binary helpers over hex strings. Generic dependency for binary format libraries (image, audio, font, archive, msgpack...): depend on it instead of duplicating hex/U16/I16/U32 read/write code.

## API

- `HexVal`, `HexDigit`, `HexByte`, `IsHex`, `BytesLen`
- `ReadU8`, `ReadU16BE/LE`, `ReadI16BE/LE`, `ReadU32BE/LE`
- `WriteU8`, `WriteU16BE/LE`, `WriteU32BE/LE`
- `ByteAt`, `SliceBytes`, `Concat`

## Dependency example

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
```

```wang
import bytes;
```

## Test

```bash
wang test tests/Bytes.test.wang
wang test --native tests/Bytes.test.wang
```
