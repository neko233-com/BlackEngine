# BlackEngine-Camera2D

**English** | [中文](README-CN.md)

Deterministic integer-pixel 2D camera for BlackEngine: deadzone follow, smoothing, world bounds clamp, zoom-to, deterministic screen shake, world/screen conversion, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

## Features

- Deadzone follow with configurable width/height (`SetDeadzone`)
- Frame-rate-independent smoothing (`SmoothMs`; 0 = instant)
- World bounds clamping with automatic centering when bounds are smaller than the viewport
- Integer-percent zoom (`SetZoom`, `ZoomTo`, range 25%..800%)
- Deterministic decaying screen shake (`Shake`, `StopShake`, phase-controlled offsets)
- World/screen coordinate conversion using effective view offset
- JSON config loader with validation-friendly error codes
- Default resources under `src/resources/` and test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-Camera2D/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (wjson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-*.json / default-*.md
└── tests/
    ├── <Suite>.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
```

## API Overview

- `New(viewportW, viewportH)`
- `SetPosition`, `SetTarget`, `SetDeadzone`, `SetSmoothMs`, `SetViewport`
- `SetBounds`, `ClearBounds`, `SetZoom`, `ZoomTo`, `Shake`, `StopShake`
- `Update(camera, dtMs)`
- `ViewX`, `ViewY`, `WorldWidth`, `WorldHeight`
- `WorldToScreenX/Y`, `ScreenToWorldX/Y`
- `LoadConfig(camera, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-camera.json`; test fixture `tests/resources/sample-camera.json`
- Tests: Camera2D.test.wang (2), Resources.test.wang (1), Fixture.test.wang (1)
- Run from the library root:

```bash
wang test tests/<Suite>.test.wang
wang test --native tests/<Suite>.test.wang
```

## License

See `LICENSE`.
