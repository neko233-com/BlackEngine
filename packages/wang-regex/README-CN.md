# wang-regex

[English](README.md) | 简体中文

纯 Wang 正则子集：字面量、`.`（不匹配换行）、`^`、`$`、`*`、`+`、`?`、`[...]`、`[^...]`、范围、`\d \D \w \W \s \S`。

## API

- `Find(pattern, text) -> RegexMatch`（`Ok`、`Error`、`Matched`、`Start`、`End`）
- `IsMatch(pattern, text) -> bool`
- `FullMatch(pattern, text) -> bool`
- `ReplaceAll(pattern, text, replacement) -> string`
- `Validate(pattern) -> string`（`""` 或错误码）

## 依赖示例

```toml
[dependencies]
regex = { git = "https://github.com/neko233-com/wang-regex", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Regex.test.wang
wang test --native tests/Regex.test.wang
```
