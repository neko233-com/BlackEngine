# wang-xml

[English](README.md) | 简体中文

小型 XML DOM 解析与序列化，支持实体处理。

## API

- `Parse` 返回元素树：属性、子节点、文本
- 实体编解码（`&amp;`、`&lt;` 等）
- `Serialize` 稳定往返

## 测试

```bash
wang test libraries/wang-xml/tests/*.test.wang
wang test --native libraries/wang-xml/tests/*.test.wang
```
