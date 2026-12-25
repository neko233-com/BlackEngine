## 1. Compiler, layout and preview

- [x] 1.1 Add seven PBR-friendly node kinds to all three ShaderGraph emitters and `examples/Pbr.shadergraph.json`.
- [x] 1.2 Add `src/EditorDocument.wang`, `src/Preview.wang`, `cli/Preview.wang`, and cross-platform `scripts/ppm2png.ps1` (pure .NET zlib/CRC/Adler).
- [x] 1.3 Add `tests/ShaderGraphEditor.test.wang` and extend `tools/test-shader-graph.ps1` to run both suites.

## 2. Verification

- [x] 2.1 `tools/test-shader-graph.ps1`: `{"ok":true,"interpreter":8,"native":8,"modules":3,"wgslBytes":1292}`; strict ownership passes for `ShaderGraph.wang`, `Preview.wang` and `EditorDocument.wang`.
- [x] 2.2 PBR graph WGSL compiles in Chrome hardware WebGPU `apple metal-3` with 0 errors.
- [x] 2.3 CPU preview CLI renders 64×64 PBR graph at time 500 ms (`hash=195012296`, P6 PPM 12301 B); `ppm2png.ps1` produces a 64×64 png, PNG chunk CRCs true and IDAT inflate length 12352 equal to `64*(1+64*3)`.

## 3. Follow-ups

- [ ] 3.1 Build an interactive GUI node editor and real-time GPU material preview window consuming these documents.
- [ ] 3.2 Add vertex-stage graphs, multi-target PBR G-buffer outputs and project texture bindings.
