## ADDED Requirements

### Requirement: PBR graph emits vertex stage and four G-buffer targets

The ShaderGraph package SHALL accept `be.shadergraph.pbr/1` documents with a vertex displacement subgraph and five G-buffer slots, and emit matching WGSL, GLSL 330 and MSL shaders with explicit LOD vertex texture sampling and four color attachments.

#### Scenario: Example PBR surface on hardware WebGPU

- **WHEN** `cli/Pbr.wang -- example wgsl` is compiled on `apple metal-3` and drawn into four `rgba8unorm` attachments
- **THEN** shader module compilation reports zero errors, render pipeline creation succeeds, and all four attachments contain non-zero rendered pixels

### Requirement: Existing fragment shader output stays byte-compatible

The `Bindings` / `EmitBody` refactor SHALL preserve the exact emitted source of existing `be.shadergraph/1` graphs.

#### Scenario: Rim WGSL byte count

- **WHEN** `cli/Main.wang -- examples/Rim.shadergraph.json wgsl` runs
- **THEN** emitted WGSL remains 1292 bytes

### Requirement: Pure Wang BE2/BEM3 decoder validates and matches Web decoding

`src/core/SceneFormat.wang` SHALL decode BE2 and chunked BEM3 into the flat float64 stream, reject malformed containers and behavior tables, and accept up to 1048576 triangles within 138674680 bytes.

#### Scenario: Cooked fixtures and 65537-triangle BEM3

- **WHEN** `tools/test-scene-format.ps1` runs
- **THEN** Wang VM 3/3, native 3/3 and Web `bem3.test.mjs` 3/3 pass; cooked BE2 and BEM3 fixtures decode to identical float streams, and BEM3 with 65537 triangles decodes while BE2 rejects it
