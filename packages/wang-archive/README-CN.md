# wang-archive

[English](README.md) | 简体中文

Stored（method 0）ZIP 归档读写与 CRC32。

## API

- `AddStored`/`Build` 生成合法 ZIP 本地头、中央目录与 EOCD
- `Parse`/`Find` 读取 stored 条目并校验结构
- `Crc32` 计算 hex 数据校验值

## 测试

```bash
wang test libraries/wang-archive/tests/*.test.wang
wang test --native libraries/wang-archive/tests/*.test.wang
```
