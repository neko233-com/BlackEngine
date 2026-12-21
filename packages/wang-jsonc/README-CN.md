# wang-jsonc

[English](README.md) | 简体中文

基于 `wang-json` 的 JSONC（支持 `//`、`/* */` 注释与尾逗号）解析库。字符串内容（含 URL 中的 `//`、转义引号）完整保留。

## API

- `Parse(text) -> wjson.Doc`
- `Clean(text) -> string`（`StripComments` + `StripTrailingCommas`）
- `StripComments(text) -> string`、`StripTrailingCommas(text) -> string`
- `Stringify(v) -> string`

## 依赖示例

```toml
[dependencies]
jsonc = { git = "https://github.com/neko233-com/wang-jsonc", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/JsonC.test.wang
wang test --native tests/JsonC.test.wang
```
