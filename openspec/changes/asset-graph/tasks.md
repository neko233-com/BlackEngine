## 1. Build and publish

- [x] 1.1 Root: graph authoring, validation, dependency cooking, signed publisher, selective transfer tests and docs/asset-graph.md. Own top-level tools except platform packers and update-bundle.ps1, assets, openspec and tools/ios.
- [x] 1.2 Root: player.ps1, iOS packer and Swift graph resolution, export check.
- [ ] 1.3 Compile and run signed Apple device build.
- [x] 1.4 Root: isolated live graph watcher, invalid edit recovery and same-process GPU test.

## 2. Selective delivery

- [x] 2.1 Windows: tools/update-bundle.ps1, tools/windows/, docs/windows-player.md. Installed MSI, update and readback.
- [x] 2.2 Android: tools/pack-apk.wang.ps1, tools/android/, docs/android-player.md. JVM and MuMu verification.
- [x] 2.3 Web: tools/pack-web.ps1, web/, docs/webgpu-web-validation.md. Browser and worker verification.
- [x] 2.4 Root: OpenSpec strict validation, regression and cross-platform evidence review.

## Evidence — 2026-12-12

- build/test-graph.log: 512-node diamond chain, 19 rejections, deterministic ordering, cache repair, selective scene and nested WAV cooking, two iOS ZIP inspections. No Xcode or device result.
- build/graph-preview/8f23996d6aee4cf68b5d4b64cdddd7b3/report.json: installed Player PID 7696, three committed generations. The bad edit and restored frame matched the initial frame; the palette and tint edit fetched 271 bytes.
- build/windows/verify-graph.log: installed Windows x64 MSI, 105 GPU samples. build/windows/installed/graph-limit.log: 262144-byte boundary. https-compat.log: prior BE4 loopback suite, 197 requests.
- build/android-validation/report.json: MuMu Android 15 installation hash verified. build/android-graph/quiet and default: local signed fixture live change, invalid update retention and offline restart, not Internet or ARM64 hardware.
- build/web/webgpu-graph-published.json: real publisher and Edge readbacks for two selectors and offline checks. build/graph-node.log: 14 Node tests. build/be-graph-gate.log: 769 interpreted + 769 native, zero unsupported. Both OpenSpec changes passed strict validation.
