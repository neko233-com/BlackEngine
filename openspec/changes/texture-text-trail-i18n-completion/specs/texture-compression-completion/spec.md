## ADDED Requirements

### Requirement: BC7 all-mode decoding and encoding
The BC7 codec SHALL decode blocks in all eight official modes and SHALL provide deterministic encoders for modes 0–7 (multi-subset partition search for modes 0–3/7, rotation/index-mode search for mode 4, separate alpha streams for mode 5/7, best-of mode 5/6 selection preserved), returning valid 16-byte blocks whose decoding stays bounded.

#### Scenario: All mode oracle vectors
- **WHEN** the recorded oracle blocks for modes 0 through 7 are decoded
- **THEN** every pixel matches the oracle output on both the interpreter and native backends

#### Scenario: Per-mode encoding vectors
- **WHEN** sample blocks are encoded with each mode 0–4 and 7 encoder
- **THEN** each block reports the expected mode and decodes to the recorded oracle pixels, and encoding is deterministic

#### Scenario: Mode 5 and best-of selection
- **WHEN** a block with separable color and alpha gradients is encoded with the best selector
- **THEN** the result is a valid 16-byte BC7 block whose decoded squared error does not exceed mode 6 alone

### Requirement: ASTC multi-grid RGBA encoding and ETC2/EAC alpha and extended modes
The ASTC encoder SHALL fit RGBA endpoints including alpha for single-partition single-plane blocks and support weight grids 4x4, 4x3, 3x4, 4x2, 2x4, 3x3, 2x3 and 3x2 with deterministic lowest-error selection. ETC2 SHALL encode/decode EAC alpha blocks and RGBA8 ETC2_EAC blocks, and SHALL encode T, H and planar extended blocks (explicit entry points or automatic lowest-error selection). Texture cooking SHALL preserve alpha for BC7, ASTC and ETC2 using premultiplied alpha-weighted mips, emitting `0x9278` for non-opaque ETC2.

#### Scenario: Non-opaque ASTC cooking and grid selection
- **WHEN** an RGBA image with varying alpha is packed as ASTC
- **THEN** the high-alpha block decodes with high alpha and the low-alpha block decodes with low alpha, mip levels are emitted, and explicit grid requests decode with the requested weight grid

#### Scenario: ETC2 EAC alpha block and cooking
- **WHEN** a non-opaque RGBA image is packed as ETC2
- **THEN** packing emits RGBA8_ETC2_EAC blocks whose alpha round-trips within the encoded error bound, opaque blocks remain 8-byte RGB8 blocks, and no silent alpha drop occurs
