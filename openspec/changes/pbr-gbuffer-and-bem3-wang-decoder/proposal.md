## Why

Production use needs a deferred PBR material pipeline with a vertex displacement stage and four G-buffer targets, and a pure Wang BE2/BEM3 scene decoder for Wang-based native hosts and headless probes.

## What Changes

- Expose reusable `Bindings` / `EmitBody` from `ShaderGraph.wang` without changing existing WGSL/GLSL/MSL fragment output.
- Add `packages/BlackEngine-ShaderGraph/src/PbrGraph.wang` implementing `be.shadergraph.pbr/1` (vertex displacement + five G-buffer slots) emitting WGSL, GLSL 330 and MSL.
- Add `cli/Pbr.wang`, `examples/Pbr.shadergraph.json` equivalent `PbrGraph.Example()`, and `tests/PbrGraph.test.wang`; extend `tools/test-shader-graph.ps1` to 11 VM + 11 native tests.
- Add `src/core/SceneFormat.wang` pure Wang BE2/BEM3 decoder and `tests/SceneFormat.test.wang`, plus `tools/test-scene-format.ps1`.
- Align BEM3 maximum size to 138674680 bytes in `ConvertBem3.wang`, `SceneFormat.wang`, `tools/pack-web.ps1` and `docs/interface-lock.md`.

## Capabilities

### New Capabilities

- `pbr-gbuffer-and-bem3-wang-decoder` covers the PBR vertex/G-buffer graph compiler and the pure Wang BE2/BEM3 decoder.

## Impact

`be.shadergraph/1` source compatibility and generated fragment shader bytes stay unchanged. Player deferred lighting pass, native C++/Java/Swift host BEM3 loaders and Windows/WeChat device acceptance remain outside this change.
