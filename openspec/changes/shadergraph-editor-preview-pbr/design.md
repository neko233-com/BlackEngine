## Decisions

New PBR-friendly operations keep the existing vec4 data model; `Dot` broadcasts a scalar to all four channels, `Fresnel` computes `pow(1 - saturate(a), b)`, `Normalize` adds `0.000001` before normalization to avoid zero-length NaNs, and `Step` uses `edge=a, x=b`. All three shader targets receive the same semantics.

Editor layout is stored separately from the core graph so compiled shader hashes are unaffected by node positions. `be.shadergraph.editor/1` wraps `graph` and `layout`; duplicate keys are rejected by jsonwire before parsing, and every layout id must exist in the core graph.

CPU preview evaluates nodes in the compiler's topological order using float64 thousandths for rendering only (not simulation), an 8x8 deterministic checker texture and bounded preview sizes 1..512. P6 PPM bytes convert to PNG via pure .NET zlib/CRC/Adler code so macOS/Windows/Linux hosts behave alike.

## Risks / Trade-offs

CPU preview is not bit-identical to GPU rasterization and uses a fixed checker texture rather than arbitrary project textures. It verifies graph arithmetic, not host pipeline bindings. Multi-target PBR outputs (roughness/metallic/normal G-buffer) and vertex displacement graphs are still absent.
