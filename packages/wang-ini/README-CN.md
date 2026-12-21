# wang-ini

[English](README.md) | 简体中文

纯 Wang INI 解析/序列化库：分区、key=value、`;`/`#` 注释、引号值、类型化读取。

## API

- `Parse(text) -> Ini`（`Ok`、`Error`、`Sections`）
- `Get`、`GetInt`、`GetBool`、`HasKey`、`Set`、`Sections`、`Stringify`

## 依赖示例

```toml
[dependencies]
ini = { git = "https://github.com/neko233-com/wang-ini", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Ini.test.wang
wang test --native tests/Ini.test.wang
```
