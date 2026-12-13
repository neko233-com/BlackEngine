## 1. Integrate

- [x] 1.1 Root: project authoring, gameplay bridge, BE2 cooker/validator, native AOT and tests.
- [x] 1.2 Windows: tools/windows and docs/windows-player.md; actual install, input, GPU readback, updates.
- [x] 1.3 Android: tools/android, tools/pack-apk.wang.ps1, docs/android-player.md; actual MuMu install, touch, GPU and updates.
- [x] 1.4 Web: web, tools/pack-web.ps1, docs/webgpu-web-validation.md; compiled project gameplay on WebGPU and browser checks.
- [x] 1.5 Root: Apple source export with ABI check.
- [ ] 1.6 Apple archive, sign and run on iOS device.
- [x] 1.7 Root: evidence, docs, regressions and OpenSpec.

## Evidence

- See [local results](../../../docs/project-gameplay.md). Readbacks, source mutation tests, bad actors, score retention and package hashes are separate checks.
- Hub: build/smoke-50fdc6f24a/ in the sibling product. Editor: build/gameplay-final.log. Engine: build/game-final.log, build/game-be.log, build/game-abi-final.log, build/game-neutral.log, build/game-orbit.log.
- Installation hashes in docs describe the installed packages. A subsequent Wang compiler change avoided starting a worker pool at standalone shutdown. The rebuilt CLI also passed an isolated Windows 55-readback game, iOS source bridge, new Web gameplay Node ABI, and template checks; those rechecks did not overwrite tested installers.
