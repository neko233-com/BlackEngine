# wang-regex

English | [简体中文](README-CN.md)

Pure Wang regex subset: literals, `.` (non-newline), `^`, `$`, `*`, `+`, `?`, `[...]`, `[^...]`, ranges, `\d \D \w \W \s \S`.

## API

- `Find(pattern, text) -> RegexMatch` (`Ok`, `Error`, `Matched`, `Start`, `End`)
- `IsMatch(pattern, text) -> bool`
- `FullMatch(pattern, text) -> bool`
- `ReplaceAll(pattern, text, replacement) -> string`
- `Validate(pattern) -> string` (`""` or error code)

## Dependency example

```toml
[dependencies]
regex = { git = "https://github.com/neko233-com/wang-regex", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Regex.test.wang
wang test --native tests/Regex.test.wang
```
