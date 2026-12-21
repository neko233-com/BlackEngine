# wang-msgpack

[English](README.md) | 简体中文

MessagePack 编解码：整数、布尔、nil、字符串、数组和 map。

## API

- `Encode`/`Decode` 紧凑二进制 hex 格式
- 支持有/无符号整数宽度、字符串/数组/map 头
- 无外部依赖

## 测试

```bash
wang test libraries/wang-msgpack/tests/*.test.wang
wang test --native libraries/wang-msgpack/tests/*.test.wang
```
