## Why

ShaderGraph had a document model, CPU preview and PBR emitter but no interactive editor or real-time GPU preview surface.

## What Changes

- Add `packages/BlackEngine-ShaderGraph/src/GuiEditor.wang`: pure-Wang interactive graph state machine with node hit-test, drag, pan/zoom, transactional add/delete/field edit, bounded undo, deterministic canvas drawing with embedded CPU preview thumbnail, and PBR G-buffer emission.
- Add `packages/BlackEngine-ShaderGraph/web/editor.html`, `editor.mjs`, `editor-server.mjs`: browser node editor and real-time WebGPU fragment/PBR G-buffer preview compiling every edit through the current Wang Release compiler.
- Add `tests/GuiEditor.test.wang` (3/3 VM+native), `web/verify-gui-preview.mjs`, `scripts/kiri/sg-gui-check.wang`, and extend `tools/test-shader-graph.ps1` to 14 VM + 14 native.

## Capabilities

### New Capabilities

- `shadergraph-gui-realtime-preview` defines the interactive ShaderGraph editor state and real-time WebGPU preview host.

## Impact

Core `be.shadergraph/1`, `be.shadergraph.editor/1` and `be.shadergraph.pbr/1` formats are unchanged. The `-Game` Web gameplay ABI migration remains separate.
