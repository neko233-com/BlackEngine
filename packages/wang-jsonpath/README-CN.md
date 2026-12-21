# wang-jsonpath

[English](README.md) | 简体中文

基于 `wang-json` 的真实依赖实现的 JSONPath 子集查询库。支持 `$.a.b[0]`、`['key']` / `["key"]`、`[index]`、`[*]` / `.*`、`..key` 递归下降。

## 依赖

```toml
[dependencies]
wjson = { git = "https://github.com/neko233-com/wang-json", tag = "v0.1.0" }
jsonpath = { git = "https://github.com/neko233-com/wang-jsonpath", tag = "v0.1.0" }
```

## API

- `Query(root, path) -> QueryResult`（`Ok`、`Error`、`Values`）
- `First(root, path) -> JValue`（缺失返回 `Null`）
- `Count(root, path) -> int64`

## 测试

```bash
wang test tests/JsonPath.test.wang
wang test --native tests/JsonPath.test.wang
```
