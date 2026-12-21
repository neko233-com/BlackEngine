# wang-archive

English | [简体中文](README-CN.md)

Stored (method 0) ZIP archive writer/reader and CRC32.

## APIs

- `AddStored`/`Build` create valid ZIP local headers, central directory and EOCD
- `Parse`/`Find` read stored entries and validate structure
- `Crc32` check value in hex data units

## Test

```bash
wang test libraries/wang-archive/tests/*.test.wang
wang test --native libraries/wang-archive/tests/*.test.wang
```
