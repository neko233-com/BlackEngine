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

## Resources

- `src/resources/`: `manifest.json` (library manifest) and `default-routes.txt` (default `METHOD PATTERN HANDLER` table)
- `tests/resources/`: test fixtures loaded through sandboxed `io.read_all`
- `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `RegisterRoutes(r, text)`, `ValidateRoutes(text)`
- Validation tests: `tests/Resources.test.wang`
