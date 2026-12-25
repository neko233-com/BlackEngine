## ADDED Requirements

### Requirement: PBR-friendly nodes emit consistently on three targets

The compiler SHALL accept `Dot`, `Step`, `Fresnel`, `Abs`, `Frac`, `Normalize` and `Smoothstep` and emit matching WGSL, GLSL 1.20 and MSL expressions.

#### Scenario: PBR preview graph

- **WHEN** `examples/Pbr.shadergraph.json` is compiled
- **THEN** all three targets contain the new operations and the generated WGSL compiles on hardware WebGPU with zero errors

### Requirement: Editor layout validates without changing shader hash

The editor document SHALL validate core graph, unique layout ids and position bounds, and SHALL preserve the compiled core graph hash across layout changes.

#### Scenario: Layout round trip

- **WHEN** a layout is attached to `Rim`, serialized and reopened
- **THEN** positions round-trip in sorted id order, the core graph hash is unchanged, and unknown ids, duplicate ids or duplicate keys are rejected

### Requirement: CPU preview produces deterministic pixels

The preview SHALL evaluate the graph at a given UV/time/vertex color and emit deterministic P6 PPM bytes convertible to valid PNG.

#### Scenario: 64x64 PBR preview

- **WHEN** `cli/Preview.wang` renders `examples/Pbr.shadergraph.json` at 64x64 and time 500 ms
- **THEN** two evaluations yield the same hash and non-uniform non-black RGB, and `ppm2png.ps1` produces a valid 64x64 PNG with valid CRCs and decompressible IDAT
