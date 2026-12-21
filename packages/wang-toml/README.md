# wang-toml

English | [简体中文](README-CN.md)

Pure Wang TOML subset parser: `#` comments, `[table]`, dotted keys, `key = value`; string values unquoted, int/bool/array/inline-table values exposed as trimmed raw text.

## API

- `Parse(text) -> Toml` (`Ok`, `Error`, `Entries`)
- `Get`, `GetInt`, `GetBool`, `Has`, `Keys`

## Dependency example

```toml
[dependencies]
toml = { git = "https://github.com/neko233-com/wang-toml", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Toml.test.wang
wang test --native tests/Toml.test.wang
```
