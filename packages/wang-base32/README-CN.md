# wang-base32

[English](README.md) | 简体中文

基于 `wang-bytes` 的 RFC 4648 Base32 编解码（十六进制字节窗口）。

## API

- `Encode(hex) -> string`（大写、`=` 补齐）
- `Decode(text) -> Base32Result`（`Ok`、`Error`、`Hex`）

## 依赖示例

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
base32 = { git = "https://github.com/neko233-com/wang-base32", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Base32.test.wang
wang test --native tests/Base32.test.wang
```
