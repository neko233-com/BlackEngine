# wang-yaml

English | [简体中文](README-CN.md)

Safe indentation-based YAML subset parser (maps, lists, comments, quoted strings).

## APIs

- `Parse` into dotted-key `Map<string, string>`
- Comments, quoted scalars, nested indentation
- Safe subset: no arbitrary object tags

## Test

```bash
wang test libraries/wang-yaml/tests/*.test.wang
wang test --native libraries/wang-yaml/tests/*.test.wang
```
