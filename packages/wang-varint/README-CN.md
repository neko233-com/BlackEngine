# wang-varint

[English](README.md) | 简体中文

基于 `wang-bytes` 的 LEB128 无符号变长整数与 ZigZag 有符号变长整数编解码（十六进制字节窗口）。

## API

- `EncodeUnsigned(v) -> string`、`DecodeUnsigned(hex, bytePos) -> VarintResult`（`Ok`、`Value`、`Next`、`Error`）
- `ZigZagEncode(v) -> int64`、`ZigZagDecode(v) -> int64`
- `EncodeSigned(v) -> string`、`DecodeSigned(hex, bytePos) -> VarintResult`

## 依赖示例

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
varint = { git = "https://github.com/neko233-com/wang-varint", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Varint.test.wang
wang test --native tests/Varint.test.wang
```
