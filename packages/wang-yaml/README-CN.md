# wang-yaml

[English](README.md) | 简体中文

安全的缩进式 YAML 子集解析（map、列表、注释、引号字符串）。

## API

- `Parse` 解析为点分 key 的 `Map<string, string>`
- 支持注释、引号标量与嵌套缩进
- 安全子集：不支持任意对象标签

## 测试

```bash
wang test libraries/wang-yaml/tests/*.test.wang
wang test --native libraries/wang-yaml/tests/*.test.wang
```
