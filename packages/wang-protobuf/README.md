# wang-protobuf

English | [简体中文](README-CN.md)

Protocol Buffers proto3 wire-format codec in pure Wang (hex byte windows).

- Writer/Reader: varint, zigzag (`sint32`/`sint64`), fixed32/fixed64, length-delimited string/bytes/message, packed repeated varints, unknown-field skipping.
- Field helpers omit proto3 defaults (`0`, `false`, `""`, empty bytes).
- Negative int32/int64 are encoded as ten-byte sign-extended varints.
- Schema/descriptor generation and float/double bit conversion are not included.
