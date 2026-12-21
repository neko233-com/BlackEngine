# wang-json

[English](README.md) | 简体中文

纯 Wang 通用 JSON 解析、序列化、值树与 RFC 6901 JSON Pointer 库。定位为可复用依赖：其他二方库在 `wang.toml` 声明它即可复用，不再重复手写 JSON 处理。

## 能力

- `Parse` / `Stringify`，支持对象、数组、字符串转义、整数、布尔与 null
- 类型化 `JValue` 树：`Get`、`Set`、`At`、`Push`、`Keys`、`Len`、`HasKey`、`AsString`、`AsInt`、`AsBool`
- RFC 6901 `Pointer` / `HasPointer`，支持 `~0` / `~1` 反转义
- 非法文档通过 `Doc.Error` 显式拒绝

## 依赖示例

```toml
[dependencies]
json = { git = "https://github.com/neko233-com/wang-json", tag = "v0.1.0" }
```

```wang
import json;
```

## 测试

```bash
wang test tests/Json.test.wang
wang test --native tests/Json.test.wang
```
