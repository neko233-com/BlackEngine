## 1. Build

- [x] 1.1 Shared Wang scene and repeatable compiler discovery
- [x] 1.2 Windows x64 MSI install, same-version reinstallation and rendered evidence
- [x] 1.3 Native Android APK on MuMu, package inspection and rendered evidence
- [x] 1.4 Export iOS Wang AOT sources, Metal host and XcodeGen project
- [x] 1.5 HTML WebGPU browser validation with GPU readback and unsupported-device tests
- [ ] 1.6 Compile with Xcode, sign an iOS archive and validate it on device

## 2. Resource updates

- [x] 2.1 Signed BE1 and BE2 publishing and corruption/downgrade tests
- [x] 2.2 Author a shared JSON scene and cook it to bounded binary geometry; retain last good version on failed edits
- [x] 2.3 Windows installed player, MuMu isolated test package and WebGPU live swap checks (local fixtures)
- [ ] 2.4 Verify each installed host against a real HTTPS origin, offline relaunch and key rotation
- [ ] 2.5 Multi-bundle dependencies, resumable downloads, cache budget, staged rollout and rollback — BPK2 named packages and optional groups tested on Windows, MuMu and Edge (see asset-graph). Apple device verification still pending.
- [ ] 2.6 Extend hot reload beyond the BE3 detail map to general texture sets and scripts with explicit state migration and platform restrictions. Bounded planar arrays verified on Windows, MuMu and Edge (material-layers); scene behavior tables preserve active ID, age and phase (player-behavior). General shaders and arbitrary script state migration remain open.

## 3. Release

- [x] 3.1 Interpreter regression: 781 passed, no skips or failures (build/game-be.log)
- [x] 3.2 Complete native regression: 781 passed, 0 failed, 0 unsupported across 109 files (build/game-be.log)
- [ ] 3.3 Production signing, representative games and sustained GPU/memory measurements, ARM64 device coverage and release review

See [local evidence and limitations](../../../docs/players.md). Keep this change open until verified.

## 4. BE3 texture delivery

- [x] 4.1 Texture authoring, cooker, signed publishing and contract tests (root: tools/* top-level except pack-web.ps1 and pack-apk.wang.ps1)
- [x] 4.2 Android renderer, signed cache, emulator and shared GLSL (Android: tools/android/, tools/pack-apk.wang.ps1, docs/android-player.md)
- [x] 4.3 Windows renderer, installed verification and evidence (Windows: tools/windows/, docs/windows-player.md)
- [x] 4.4 WebGPU renderer, cache and browser verification (Web: web/, tools/pack-web.ps1, docs/webgpu-web-validation.md)
- [x] 4.5 Export Metal renderer and iOS feed sources (root: tools/ios/); compilation and signed device validation remain 1.6
- [x] 4.6 Compare embedded BTX1 for all four packages and verify offline first launch on Windows, MuMu and Edge; iOS source only
- [x] 4.7 Native and interpreted manifest/lock tests, each 8/8 including disk readback (src/tools/package_manager.wang, tests/package_manager.test.wang; Wang path lookup and removal in sibling repository)

## 5. Atomic bundle delivery

- [x] 5.1 Root publisher + Windows signed downloader, resume, malformed feeds, budget and rollout tests (root: tools/* top-level except Android/Web builders)
- [x] 5.2 Windows installed GPU atomic swap verification (Windows: tools/windows/, docs/windows-player.md)
- [x] 5.3 Android renderer and resumable delivery, MuMu verification (Android: tools/android/, tools/pack-apk.wang.ps1, docs/android-player.md)
- [x] 5.4 WebGPU atomic commit, persistent resume and browser verification (Web: web/, tools/pack-web.ps1, docs/webgpu-web-validation.md)
- [x] 5.5 iOS export and signed resumable bundle source (root: tools/ios/); device verification remains 1.6

- [x] 5.6 Installed Windows updater loopback HTTPS and 2048² stress: 197 requests, 33,558,755 pinned bytes on interruption, 66 chunks reused, 12 bytes resumed (build/installed-be5.log).
- [ ] 5.7 Run archive checks and BE4 update tests on macOS / a signed physical iOS device. Windows ZIP validation alone is not sufficient.

Evidence by platform: [BE4 verification](../../../docs/bundles.md).

## 6. Native audio banks

- [x] 6.1 Authoring, cooking, validation, publish/update, BEP2, tests (root: top-level tools except Android/Web packers, assets)
- [x] 6.2 Windows player, installed native audio and GPU checks (Windows: tools/windows/, docs/windows-player.md)
- [x] 6.3 Android player, MuMu and JVM tests (Android: tools/android/, tools/pack-apk.wang.ps1, docs/android-player.md)
- [x] 6.4 Web audio, Edge and GPU tests (Web: web/, tools/pack-web.ps1, docs/webgpu-web-validation.md)
- [x] 6.5 iOS audio host and feed source export (root: tools/ios/); Apple validation remains 1.6
- [x] 6.6 Wang DSP clip replacement, interpreter and native byte checks (root: src/audio/audio_system.wang, tests/audio_system.test.wang)

## 7. Native compilation and real GPU regression

- [x] 7.1 Native Vulkan full pipeline readback compared to the interpreter; no device skip (src/tools/native_frame.wang, scripts/verify-native-frame.ps1). RTX 5070 Ti: 4085 scene pixels, 522 colors; PNG and both streams identical.
- [x] 7.2 Resolve previously unsupported Wang pointer, logging and file/process paths with sibling Wang's native-engine-parity change. All BlackEngine native suites passed (3.2); this is not full coverage of the language.
- [x] 7.3 Fix offset-camera projection, actual vertex Z and mapped matrix writes in GPU probes (src/graphics/gpu_{scene,post,depth,ui}.wang, tests/gpu_scene.test.wang). Three independent pairs of PNGs matched; see docs/visual-verification.md.
