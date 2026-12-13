## 1. Authoring and native runtime

- [x] 1.1 Root: Wang runtime, scene tools, assets, top-level tools except Android/Web packers, tests, docs and OpenSpec.
- [x] 1.2 Root: Swift/Metal source, behavior adapter, validation and iOS export.
- [ ] 1.3 Apple build, sign and execute on hardware.

## 2. Platform integration

- [x] 2.1 Windows: tools/windows, docs/windows-player.md, installed MSI and WGL readback.
- [x] 2.2 Android: tools/android including shared GLSL, tools/pack-apk.wang.ps1, docs/android-player.md. JVM and MuMu.
- [x] 2.3 Web: web/, tools/pack-web.ps1, docs/webgpu-web-validation.md, actual browser tests.
- [x] 2.4 Root: evidence review, engine regressions, OpenSpec strict validation.
- [x] 2.5 Windows: verify minimal user-authored scenes in addition to reference fixture coverage.
- [x] 2.6 Android: verify a stationary custom scene in addition to the animated MuMu probe.
