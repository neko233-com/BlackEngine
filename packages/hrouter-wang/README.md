# hrouter-wang

English | [简体中文](README-CN.md)

Gin-style HTTP router for Wang, pure Wang, no runtime dependencies. Third-party library (suffix `-wang`).

## Features
- `GET` / `POST` / `PUT` / `DELETE`, generic `Add` / `Handle`
- `:param` and `*wildcard` routes, `Group` prefix + middleware chain
- `Lookup` -> `Match{Found, Handler, Params, Chain, Allowed}`; `NoRoute`; `Param`; `RouteCount`

## Test
```bash
wang test tests/HRouter.test.wang
wang test --native tests/HRouter.test.wang
```
