# wang-jsonc

English | [简体中文](README-CN.md)

JSONC (JSON with `//` / `/* */` comments and trailing commas) built on `wang-json`. String contents (including `//` inside URLs and escaped quotes) are preserved.

## API

- `Parse(text) -> wjson.Doc`
- `Clean(text) -> string` (`StripComments` + `StripTrailingCommas`)
- `StripComments(text) -> string`, `StripTrailingCommas(text) -> string`
- `Stringify(v) -> string`

## Dependency example

```toml
[dependencies]
jsonc = { git = "https://github.com/neko233-com/wang-jsonc", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/JsonC.test.wang
wang test --native tests/JsonC.test.wang
```
