## ADDED Requirements

### Requirement: Bounded chunked 32-bit scene container

The engine SHALL encode and decode `BEM3` with 32-bit chunk/triangle counts, optional behavior header, exact chunk lengths and at least 65537 triangles.

#### Scenario: More than 65536 triangles

- **WHEN** a BEM3 scene with 65537 triangles is split into chunks and decoded
- **THEN** the resulting vertex stream has `65537*33` floats and matches the material and behavior validation rules of BE2

### Requirement: Preserve BE2 import semantics

Converting a valid BE2 scene to BEM3 SHALL preserve header uniforms, behavior table and triangle bytes exactly, while BE2 files continue to decode unchanged.

#### Scenario: Behavior scene conversion

- **WHEN** `cook-scene.ps1 -Bem3` converts `assets/behavior.scene.json`
- **THEN** decoded uniforms, vertices and behavior table match the BE2 cook byte-for-byte, and the WebGPU player accepts the BEM3 `base.bemesh`

### Requirement: Reject malformed BEM3

Invalid version, flags, reserved word, counts, chunk totals, truncation or non-finite values SHALL fail before rendering.

#### Scenario: Bad header or chunk

- **WHEN** version, chunkCount, triangleCount or a payload float is corrupted
- **THEN** decoding throws a BEM3 or BE2 validation error and never silently falls back
