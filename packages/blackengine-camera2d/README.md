# BlackEngine-Camera2D

**English** | [中文](README-CN.md)

Deterministic integer-pixel 2D camera for BlackEngine: deadzone follow, smoothing, world bounds clamp, zoom-to, deterministic screen shake, world/screen conversion, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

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
│   ├── Resources.wang    # manifest/config validators (WangJson)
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

## Wang / BlackEngine compatibility

Requires Wang **1.0.11**, declares BlackEngine **>=0.5.0**; exact v3 lock pins `WangJson` public commit `773cb30ac82968053c8108b3193bffce6f522b84`. Original three test files: actual official Mac ARM64 `CWANG=0` strict ownership zero and Source VM/WBC each **4/4**; exact same source independently Linux x64 native **4/4** in [run52811314612](https://github.com/neko233-com/BlackEngine/actions/runs/52811314612) (artifact summary SHA256 `9276bb9759acaf4ba6a6b61d3259f55c8e20d0ecd3e66c38975a2d589ba802f2`). This is focused mono source qualification, not a full engine/platform claim.

Immutable [component source release v0.1.1](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-camera2d-v0.1.1) equals `1a5183b6b756312e1fe84971e127d75aeb34f6df`; actual independent two-package installed source graph used the same-tree [shared selector mono-inventory-camera-v0.1.1](https://github.com/neko233-com/BlackEngine/tree/mono-inventory-camera-v0.1.1), strict194/6 zero and exact Source marker in [run52813321990](https://github.com/neko233-com/BlackEngine/actions/runs/52813321990), receipt SHA256 `1a55f70d8819016290a9e8256d4db194720b45e4ede37d8d7833edd7de1d4220`. Distinct PascalCase aliases `GameInventory`, `GameCamera2D` avoid compiler-reserved names. No separately repeated install per component tag.
