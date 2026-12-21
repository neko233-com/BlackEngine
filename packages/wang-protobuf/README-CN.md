# wang-protobuf

[English](README.md) | 简体中文

纯 Wang 实现的 Protocol Buffers proto3 线格式编解码器（十六进制字节窗口）。

- Writer/Reader：varint、zigzag（`sint32`/`sint64`）、fixed32/fixed64、长度分隔 string/bytes/message、packed repeated varint、未知字段跳过。
- 字段辅助函数省略 proto3 默认值（`0`、`false`、`""`、空 bytes）。
- 负 int32/int64 编码为 10 字节符号扩展 varint。
- 不包含 schema/descriptor 生成和 float/double 位转换。
