## Decisions

`EmitBody` factors node expression generation out of `EmitSource` so PBR slots share the exact same DAG semantics, topological order and target-specific expressions. Default bindings reproduce the previous fragment output byte-for-byte (Rim WGSL remains 1292 bytes).

`be.shadergraph.pbr/1` keeps the vertex displacement graph and five G-buffer slots as `be.shadergraph/1` subgraphs or bounded thousandth integers. Vertex texture sampling uses an explicit LOD (`textureSampleLevel`, `textureLod`, `sampleLevel`) because implicit derivatives are illegal in vertex shaders. Fragment outputs target four MRT attachments: base_color, metallic_roughness, normal_depth, emissive.

`SceneFormat.wang` validates BE2/BEM3 headers, chunks, finite values, per-triangle material consistency and the 120-word behavior table before returning the flat float64 stream. The maximum BEM3 byte count is derived from 24 + (21 + 99) * 4 + 65536 * 4 + 1048576 * 132 = 138674680, matching the Web decoder.

## Risks / Trade-offs

Vertex displacement and G-buffer emission are verified by hardware WebGPU compilation, pipeline creation and pixel readback on macOS M4, not by a full deferred lighting renderer. Native C++/Java/Swift platform glue still decodes BE2 only; this change provides the Wang decoder but does not replace those host loaders.
