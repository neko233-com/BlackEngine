# wang-jsonpath

English | [简体中文](README-CN.md)

JSONPath query subset built as a real dependency on `wang-json`. Supports `$.a.b[0]`, `['key']` / `["key"]`, `[index]`, `[*]` / `.*`, and `..key` recursive descent.

## Dependency

```toml
[dependencies]
wjson = { git = "https://github.com/neko233-com/wang-json", tag = "v0.1.0" }
jsonpath = { git = "https://github.com/neko233-com/wang-jsonpath", tag = "v0.1.0" }
```

## API

- `Query(root, path) -> QueryResult` (`Ok`, `Error`, `Values`)
- `First(root, path) -> JValue` (`Null` when missing)
- `Count(root, path) -> int64`

## Test

```bash
wang test tests/JsonPath.test.wang
wang test --native tests/JsonPath.test.wang
```
