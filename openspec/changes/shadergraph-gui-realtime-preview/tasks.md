## 1. Interactive GUI core

- [x] 1.1 Add `src/GuiEditor.wang` with `GuiState` methods and deterministic `GuiDraw`, `GuiPreview`, `GuiPbrEmit`.
- [x] 1.2 Add `tests/GuiEditor.test.wang` and extend `tools/test-shader-graph.ps1` to 14 VM + 14 native with strict ownership on five modules.

## 2. Real-time WebGPU preview

- [x] 2.1 Add `web/editor.html`, `web/editor.mjs`, `web/editor-server.mjs` compiling through `cli/Main.wang` / `cli/Pbr.wang`.
- [x] 2.2 Add `web/verify-gui-preview.mjs` and `scripts/kiri/sg-gui-check.wang`.

## 3. Verification

- [x] 3.1 `tools/test-shader-graph.ps1`: `{"ok":true,"interpreter":14,"native":14,"modules":3,"wgslBytes":1292,"pbrWgslBytes":3633}`.
- [x] 3.2 `node packages/BlackEngine-ShaderGraph/web/verify-gui-preview.mjs`: `{"ok":true,"initialPixels":[61,61,255,255],"pbrPixels":[219,0,0,255],"edits":2,"compiles":4,"error":"","logs":[]}`.
- [x] 3.3 Windows PE32+ Wine `scripts/kiri/sg-gui-check.wang`: `kiri-sg-gui-ok hash=-573957408626221 pbrBytes=3119` (matches macOS VM).

## 4. Follow-ups

- [ ] 4.1 Project texture bindings and interactive 3D material viewport in the GUI host.
- [ ] 4.2 Migrate `-Game` Web gameplay ABI (`web/compile-game.ps1`) off the retired C++ emitter gate to a defined wang-embed WASM ABI.
