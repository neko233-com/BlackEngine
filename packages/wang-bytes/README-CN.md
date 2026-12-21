# wang-bytes

[English](README.md) | 简体中文

纯 Wang 十六进制字节读写辅助库，作为二进制格式库（image、audio、font、archive、msgpack 等）的通用依赖，避免重复实现 hex/U16/I16/U32 读写。

## API

- `HexVal`、`HexDigit`、`HexByte`、`IsHex`、`BytesLen`
- `ReadU8`、`ReadU16BE/LE`、`ReadI16BE/LE`、`ReadU32BE/LE`
- `WriteU8`、`WriteU16BE/LE`、`WriteU32BE/LE`
- `ByteAt`、`SliceBytes`、`Concat`

## 依赖示例

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
```

```wang
import bytes;
```

## 测试

```bash
wang test tests/Bytes.test.wang
wang test --native tests/Bytes.test.wang
```
