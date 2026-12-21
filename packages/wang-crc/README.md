# wang-crc

English | [简体中文](README-CN.md)

CRC32 (IEEE), CRC16/Modbus and Adler32 checksums over hex byte windows, built on `wang-bytes`.

## API

- `Crc32(hex) -> int64`, `Crc32Hex(hex) -> string` (8 lowercase hex)
- `Crc16Modbus(hex) -> int64`
- `Adler32(hex) -> int64`

## Dependency example

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
crc = { git = "https://github.com/neko233-com/wang-crc", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Crc.test.wang
wang test --native tests/Crc.test.wang
```
