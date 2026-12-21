# hrouter-wang

[English](README.md) | 简体中文

纯 Wang 实现的 Gin 风格 HTTP 路由库，无运行时依赖，第三方库（`-wang` 后缀）。

## 能力
- `GET` / `POST` / `PUT` / `DELETE` 与通用 `Add` / `Handle`
- `:param` 与 `*wildcard` 路由、`Group` 前缀与中间件链
- `Lookup` 返回 `Match{Found, Handler, Params, Chain, Allowed}`；`NoRoute`；`Param`；`RouteCount`

## 测试
```bash
wang test tests/HRouter.test.wang
wang test --native tests/HRouter.test.wang
```

## 资源

- `src/resources/`：`manifest.json`（库清单）与 `default-routes.txt`（默认 `METHOD PATTERN HANDLER` 路由表）
- `tests/resources/`：测试资源，通过沙箱 `io.read_all` 加载
- `src/Resources.wang`：`ManifestJson`、`ValidateManifest`、`RegisterRoutes(r, text)`、`ValidateRoutes(text)`
- 资源验证用例：`tests/Resources.test.wang`
