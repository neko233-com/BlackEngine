# wang-gltf

glTF 2.0 JSON resource loader in pure Wang:

- `Parse(text) -> Document`: asset header/version gate, scenes, nodes (matrix/TRS), meshes/primitives/attributes, accessors (min/max/sparse flag), bufferViews, buffers, PBR materials, textures/images/samplers, animations (samplers/channels), skins and cameras.
- `DecodeDataUri(uri) -> UriData`: base64 data URIs (`base64` only; percent-encoded URIs rejected).
- `DecodeAccessor(doc, buffers, index) -> AccessorData`: little-endian component decode for byte/ubyte/short/ushort/uint/float, byteStride, normalized integers, SCALAR/VEC*/MAT*, plus sparse substitution (with or without a base bufferView, strictly increasing index validation, normalized sparse values). Malformed or out-of-range sparse layouts return explicit errors (`invalid_sparse`, `bad_sparse_index`, `bad_sparse_count`, etc.).
- `ParseGlb(data) -> Glb`: GLB 2.0 container (header, JSON chunk with padding/NUL trim, optional BIN chunk, 4-byte alignment and bounds checks).
- `ResolveBuffer(doc, index, glbBin, externalBytes)` / `ResolveBuffers(doc, glbBin, external)`: data URI, GLB BIN chunk and host-supplied external buffer resolution with byteLength checks.
- `ReadIndices` for unsigned SCALAR triangle/line indices.
- `LocalMatrix`, `Multiply`, `WorldMatrices`: column-major TRS/matrix transforms.

Host loads external buffer URIs and passes byte buffers by index to `ResolveBuffers`. No file/network I/O.
