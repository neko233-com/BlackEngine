## Why

Material variants currently require hand-written backend shader source. A small authored node graph can cover common stylized, 2D, post-processing and lightweight material effects without depending on a GPU editor or a host plugin.

## What Changes

- Add the independent `BlackEngine-ShaderGraph` Wang package with a bounded JSON DAG format (`be.shadergraph/1`).
- Validate duplicate keys, node fields, references and cycles, then emit deterministic WGSL, GLSL 1.20 or MSL fragment source.
- Expose deterministic compilation, three target emitters, a read-only CLI, transactional numeric edits and package-catalog integration.

## Capabilities

### New Capabilities

- `shader-graph-compiler` defines graph authoring, validation, target emission and host binding contracts.

## Impact

The package is optional, pure Wang and has no GPU or window dependency. It emits fragment source only; the host supplies pipelines, vertex stages, bindings and draw calls. It is separate from the Wang Shader `*.wshader` compiler and does not add HLSL or SPIR-V emitters.
