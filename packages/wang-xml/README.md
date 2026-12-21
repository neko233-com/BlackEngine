# wang-xml

English | [简体中文](README-CN.md)

Small XML DOM parser and serializer with entity handling.

## APIs

- `Parse` returns element tree with attributes, children and text
- Entity decode/encode (`&amp;`, `&lt;`, etc.)
- `Serialize` round-trips cleanly

## Test

```bash
wang test libraries/wang-xml/tests/*.test.wang
wang test --native libraries/wang-xml/tests/*.test.wang
```
