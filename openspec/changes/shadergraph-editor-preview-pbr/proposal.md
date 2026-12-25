## Why

ShaderGraph had a compiler and CLI but no authoring layout model, no CPU preview, and few PBR-oriented nodes. Projects need a inspectable preview and reusable editor data before wiring a GUI.

## What Changes

- Extend ShaderGraph node kinds with `Dot`, `Step`, `Fresnel`, `Abs`, `Frac`, `Normalize` and `Smoothstep` across WGSL/GLSL/MSL emitters.
- Add `src/EditorDocument.wang` for `be.shadergraph.editor/1` and `be.shadergraph.layout/1` with duplicate-key checks, position validation and deterministic serialization.
- Add `src/Preview.wang` and `cli/Preview.wang` for CPU evaluation to packed RGB24/P6 PPM, plus cross-platform `scripts/ppm2png.ps1` PNG conversion.
- Add `examples/Pbr.shadergraph.json`, tests and documentation.

## Capabilities

### New Capabilities

- `shadergraph-editor-preview-pbr` defines editor layout documents, CPU preview evaluation and PBR-friendly graph nodes.

## Impact

Core graph format `be.shadergraph/1` stays compatible and all existing tests continue passing. Interactive GUI node editor, vertex-stage graphs and multi-target PBR G-buffer outputs remain separate follow-ups.
