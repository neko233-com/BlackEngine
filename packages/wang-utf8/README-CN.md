# wang-utf8

[English](README.md) | 简体中文

基于 `wang-bytes` 的 UTF-8 码点编解码与合法性校验（十六进制字节窗口）。

## API

- `CodepointHex(cp) -> string`（非法/代理区返回空串）
- `DecodeFirst(hex, bytePos) -> Utf8Char`（`Ok`、`CodePoint`、`Bytes`）
- `ValidateHex(hex) -> bool`、`CountRunes(hex) -> int64`（非法返回 -1）
- `FromCodepoints(cps) -> string`

## 依赖示例

```toml
[dependencies]
bytes = { git = "https://github.com/neko233-com/wang-bytes", tag = "v0.1.0" }
utf8 = { git = "https://github.com/neko233-com/wang-utf8", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Utf8.test.wang
wang test --native tests/Utf8.test.wang
```
