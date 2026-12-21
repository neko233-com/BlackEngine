# wang-http

[English](README.md) | 简体中文

离线 HTTP/1.1 请求与响应构造器，带确定性头部、段路由（`:param`、`*`）和目标查询串解析。

- `FetchFollow`：最多跟随 N 次重定向（301/302/303 -> GET，307/308 保持 method/body），解析绝对/根相对/路径相对 Location；已做回环测试。
- 2026-12-19：扩展 API 面，VM/native 回归通过。

Multipart form-data：确定性 `EncodeMultipart(boundary, fields, files)` 与 `PostMultipart` / `PostMultipartWithBoundary`（字段排序、头部 token 净化、真实回环测试）。
