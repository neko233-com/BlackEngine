## 1. Compiler and package

- [x] 1.1 Add the optional pure Wang `BlackEngine-ShaderGraph` package with bounded `be.shadergraph/1` parsing, duplicate-key and cycle rejection, deterministic topological ordering and dead-node pruning.
- [x] 1.2 Emit WGSL, GLSL 1.20 and MSL fragment source with documented input, uniform and resource binding contracts; reject unsupported targets.
- [x] 1.3 Add transactional numeric edits, a read-only Wang CLI, an authored example graph and package README.

## 2. Focused verification

- [x] 2.1 Run the package ownership check, `package-graph`, VM and native tests. Evidence (2026-12-25, macOS Apple M4, Wang Release): 3 modules / 95 functions / 17 structs, ownership ok; `package-graph` diagnostics empty; `tests/ShaderGraph.test.wang` 6/6 in VM and 6/6 native; `tools/test-shader-graph.ps1` returns `{"ok":true,"interpreter":6,"native":6,"modules":3,"wgslBytes":1292}`.
- [x] 2.2 Validate emitted shaders on real compilers on this host: both `Rim` and an all-node graph WGSL compile with 0 errors in Chrome WebGPU `apple metal-3` (`isFallback=false`); their GLSL 1.20 source compiles and links in the locked `wang-gui v0.3.3` OpenGL context on Apple M4; their MSL compiles through `MTLDevice.makeLibrary(source:options:)` with `fragment_main` present. This is shader compilation, not a full pipeline draw or a WebGPU host integration.
- [x] 2.3 Register alias `shader_graph` in `OptionalPackages` and update catalog counts, parity notes and shader documentation. `tests/OptionalPackages.test.wang` covers list count 42 and 25 reviewed local candidates; see the package README for the exact command.
- [x] 2.4 Raise authoring scale for large projects: 4096 nodes, node IDs and references 1..65535, 4 MiB JSON and 524288 tokens. `LargeGraphsAndHighIdsAreAccepted` covers a 301-node chain, node ID 65535, edit on ID 65535 and rejection of 4097 nodes in VM and native.

## 3. Follow-ups

- [ ] 3.1 Add a node editor view and real-time material preview that consumes the emitted contracts.
- [ ] 3.2 Add PBR-specific nodes (normal, roughness, metallic, lighting model) and vertex-stage graphs; define whether they share the `vec4` data model or introduce a typed graph.
- [ ] 3.3 Wire generated graphs into native/WebGPU pipeline resource creation and record per-backend draw evidence. The current acceptance only proves shader compilation and link.
