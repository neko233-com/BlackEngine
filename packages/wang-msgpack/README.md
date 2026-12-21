# wang-msgpack

English | [简体中文](README-CN.md)

MessagePack encoder/decoder for integers, booleans, nil, strings, arrays and maps.

## APIs

- `Encode`/`Decode` compact binary hex format
- Signed/unsigned integer widths, string/array/map headers
- No external dependencies

## Test

```bash
wang test libraries/wang-msgpack/tests/*.test.wang
wang test --native libraries/wang-msgpack/tests/*.test.wang
```
