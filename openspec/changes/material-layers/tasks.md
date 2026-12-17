## 1. Shared implementation

- [x] 1.1 Root: assets, Wang scene lanes, tests, importer and source dependencies, top-level tools except update-bundle and Android/Web packers.
- [x] 1.2 Root: iOS source, validation, Metal and export.
- [ ] 1.3 Build and run on signed Apple device.

## 2. GPU hosts and verification

- [x] 2.1 Windows: tools/windows, tools/update-bundle.ps1 and docs/windows-player.md. Installed MSI readback.
- [x] 2.2 Android: tools/android including shared GLSL shaders, tools/pack-apk.wang.ps1 and docs/android-player.md. JVM + MuMu.
- [x] 2.3 Web: web/, tools/pack-web.ps1 and docs/webgpu-web-validation.md. Browser.
- [x] 2.4 Root: interface lock, docs, strict OpenSpec, full engine regressions and evidence review.

## Evidence

See [reproduction steps and limits](../../../docs/material-layers.md). Windows, MuMu and Edge reported 1406, 86825 and 22352 changed pixels respectively; none outside the target (MuMu: one-pixel tolerance). The installed Windows preview recovered from malformed nested input without a restart. The iOS ZIP matches the source and cooked content, not proof of Metal execution.

Local logs: build/be-material-gate.log (771 interpreter, 771 native, zero unsupported), build/layers-core.log (26 negative cases), build/layers-node.log (19 tests), build/test-live-nested.log, build/material-cross.log, build/layers-{bundle,standalone,graph}.log.
