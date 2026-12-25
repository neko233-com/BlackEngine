## 1. PBR vertex/G-buffer compiler

- [x] 1.1 Factor `Bindings`/`EmitBody` out of `ShaderGraph.wang` with byte-identical Rim WGSL output (1292 bytes).
- [x] 1.2 Add `src/PbrGraph.wang`, `cli/Pbr.wang`, `tests/PbrGraph.test.wang`; extend `tools/test-shader-graph.ps1` to 11 VM + 11 native with strict ownership on four modules.

## 2. Pure Wang BE2/BEM3 decoder

- [x] 2.1 Add `src/core/SceneFormat.wang`, `tests/SceneFormat.test.wang`, `tools/test-scene-format.ps1`.
- [x] 2.2 Align BEM3 max bytes (138674680) across `ConvertBem3.wang`, `SceneFormat.wang`, `tools/pack-web.ps1` and `docs/interface-lock.md`.

## 3. Verification

- [x] 3.1 `tools/test-shader-graph.ps1`: `{"ok":true,"interpreter":11,"native":11,"modules":3,"wgslBytes":1292,"pbrWgslBytes":3633}`.
- [x] 3.2 `tools/test-scene-format.ps1`: `{"ok":true,"interpreter":3,"native":3,"web":3,"maxTriangles":1048576,"maxBytes":138674680}`.
- [x] 3.3 Chrome hardware WebGPU `apple metal-3`: PBR module 0 compile errors, 4-target pipeline `ok`, drawn triangle readback centers `[139,0,0,255]`, `[64,107,0,255]`, `[219,216,128,0]`, `[61,61,61,255]` with nonzero byte counts `2704/4056/4056/5408`.

## 4. Follow-ups

- [ ] 4.1 Wire PBR G-buffer into the full Player deferred lighting pass and project texture bindings.
- [ ] 4.2 Adopt BEM3 in native C++/Java/Swift platform loaders and signed update validation, then run Windows, iOS and Android device acceptance.
