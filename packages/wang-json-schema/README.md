# wang-json-schema

English | [简体中文](README-CN.md)

JSON Schema subset validator and RFC 6901 JSON Pointer.

## APIs

- `Validate` type/required/properties/items/minimum/maximum/minLength/maxLength/enum
- `EscapeToken`/`UnescapeToken` for JSON Pointer
- Structured error path reporting

## Test

```bash
wang test libraries/wang-json-schema/tests/*.test.wang
wang test --native libraries/wang-json-schema/tests/*.test.wang
```
