# wang-json-schema

[English](README.md) | 简体中文

JSON Schema 子集校验与 RFC 6901 JSON Pointer。

## API

- `Validate` 支持 type/required/properties/items/minimum/maximum/minLength/maxLength/enum
- `EscapeToken`/`UnescapeToken` JSON Pointer 转义
- 结构化错误路径

## 测试

```bash
wang test libraries/wang-json-schema/tests/*.test.wang
wang test --native libraries/wang-json-schema/tests/*.test.wang
```
