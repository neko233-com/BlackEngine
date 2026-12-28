# wang-json

English | [简体中文](README-CN.md)

Generic pure Wang JSON parser, serializer, value tree and RFC 6901 JSON Pointer. Designed as a reusable dependency: other second-party Wang libraries declare it in `wang.toml` and import it instead of duplicating JSON handling.

## Features

- `Parse` / `Stringify` with object, array, string escapes, integer numbers, booleans and null
- Typed `JValue` tree with `Get`, `Set`, `At`, `Push`, `Keys`, `Len`, `HasKey`, `AsString`, `AsInt`, `AsBool`
- RFC 6901 `Pointer` / `HasPointer` including `~0` / `~1` unescaping
- Rejects malformed documents with explicit `Doc.Error`

Objects and arrays share their contents across insertion and lookup. Replacing a key preserves its position. Invalid pointer escapes and array indices return null and fail `HasPointer`.

## Dependency example

```toml
[dependencies]
json = { git = "https://github.com/neko233-com/wang-json", tag = "v0.1.1" }
```

```wang
import json;
```

## Test

```bash
wang test tests/Json.test.wang
wang test --native tests/Json.test.wang
```
