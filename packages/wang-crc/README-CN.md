# wang-crc

[English](README.md) | 简体中文

基于 `wang-bytes` 的 CRC32（IEEE）、CRC16/Modbus 与 Adler32 校验和（十六进制字节窗口）。

## API

- `Crc32(hex) -> int64`、`Crc32Hex(hex) -> string`（8 位小写 hex）
- `Crc16Modbus(hex) -> int64`
- `Adler32(hex) -> int64`

## 依赖示例

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
crc = { git = "https://github.com/neko233-com/wang-crc", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Crc.test.wang
wang test --native tests/Crc.test.wang
```
