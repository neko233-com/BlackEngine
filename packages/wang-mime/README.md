# wang-mime

English | [简体中文](README-CN.md)

File extension ↔ MIME type mapping and text classification in pure Wang.

## API

- `TypeOf(ext) -> string` (strips leading dot, case-insensitive; unknown → `application/octet-stream`)
- `ExtOf(mime) -> string` (unknown → `""`)
- `IsText(mime) -> bool`

## Dependency example

```toml
[dependencies]
mime = { git = "https://github.com/neko233-com/wang-mime", tag = "v0.1.0" }
```

## Test

```bash
wang test tests/Mime.test.wang
wang test --native tests/Mime.test.wang
```
