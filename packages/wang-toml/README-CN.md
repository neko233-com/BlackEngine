# wang-toml

[English](README.md) | 简体中文

纯 Wang TOML 子集解析库：`#` 注释、`[table]`、点分键、`key = value`；字符串去引号，整数/布尔/数组/内联表保留原始文本。

## API

- `Parse(text) -> Toml`（`Ok`、`Error`、`Entries`）
- `Get`、`GetInt`、`GetBool`、`Has`、`Keys`

## 依赖示例

```toml
[dependencies]
toml = { git = "https://github.com/neko233-com/wang-toml", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Toml.test.wang
wang test --native tests/Toml.test.wang
```
