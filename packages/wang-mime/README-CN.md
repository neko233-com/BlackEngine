# wang-mime

[English](README.md) | 简体中文

纯 Wang 文件扩展名 ↔ MIME 类型映射与文本类型判断。

## API

- `TypeOf(ext) -> string`（去前导点、大小写不敏感；未知返回 `application/octet-stream`）
- `ExtOf(mime) -> string`（未知返回 `""`）
- `IsText(mime) -> bool`

## 依赖示例

```toml
[dependencies]
mime = { git = "https://github.com/neko233-com/wang-mime", tag = "v0.1.0" }
```

## 测试

```bash
wang test tests/Mime.test.wang
wang test --native tests/Mime.test.wang
```
