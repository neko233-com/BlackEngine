# wang-ini

English | [简体中文](README-CN.md)

Pure Wang INI parser/serializer with sections, key=value pairs, `;`/`#` comments, quoted values and typed getters.

## API

- `Parse(text) -> Ini` (`Ok`, `Error`, `Sections`)
- `Get`, `GetInt`, `GetBool`, `HasKey`, `Set`, `Sections`, `Stringify`

## Dependency example

```toml
[dependencies]
ini = { git = "https://github.com/neko233-com/wang-ini", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Ini.test.wang
wang test --native tests/Ini.test.wang
```
