# BGI1/BGR1 bounded pure Wang GI wire

This source phase is a portable **CPU reference and wire contract**, not a GPU
runtime, hardware acceptance or Unreal Lumen parity. It uses the actual
RealtimeGi Volume and RealtimeGiTransport.Solve. The caller owns returned
packet bytes; neither encoder nor reference retains a borrowed input or raw
host pointer. Bytes may be modified by their owner; each synchronous call
validates its current exact input and must not race mutation. Any future
asynchronous provider must acquire its own immutable checked request generation
before effects.

## Request BGI1, version 1, little endian

Exact header 128 bytes, followed by dense X-major (x + nx*(y + ny*z))
u32 materials and fixed 28-byte point records. All fields u32 unless marked
otherwise. Exact extent, no trailing or unaccounted bytes.

| Byte offset | Field |
|---:|---|
| 0 | BGI1 magic |
| 4,8 | header bytes 128, complete request bytes |
| 12,16,20 | nx, ny, nz |
| 24,28,32,36 | ray steps, bounces, cells, point count |
| 40 | sun mode 0 inactive, 1 shadowed, 2 explicitly unshadowed |
| 44 | exact conservative required ray work, not arbitrary caller budget |
| 48,52,56 | sky RGB in Q8 |
| 60,64,68 | sun RGB in Q8 |
| 72,76,80 | signed i32 Q8 snapped sun direction |
| 84,92,100 | original normalized source direction binary64 bits |
| 108 | reserved zero |
| 112,116 | exact material and point byte offsets |
| 120,124 | reserved zero |

Inactive sun fields 60..107 are all zero; active sun energy must remain
nonzero after Q8 quantization. The redundant source binary64 direction is
finite normalized and agrees with the three Q8 snapped components; positive
zero is canonical. GPU arithmetic only needs checked integers. CPU reconstruction
retains the exact original direction to avoid renormalizing an already snapped
Q8 vector and silently changing diagonal/tie semantics.

Materials use the existing RGBA8 linear reflectivity/emissive word; zero
is air, nonzero must have alpha>0. Point records are seven u32 values:
x/y/z Q8 snapped grid coordinates, radius Q8, RGB Q8. The point must be
within an air cell, radius1..65536 Q8 (1/256..256 cells). World origin/cell
size are removed by checked normalization, not GPU state. Linear
sky/point/sun channels 0..1,048,320 (Q8 4095); output channels permit
saturated accumulation to 1,048,575. Dims3..256, cells≤32,768, steps1..64,
bounces1..4, points≤16, work≤16,777,216, request≤131,648B. Required work is
the existing reference bound including conservative tied-neighbor DDA
light work; source export rejects insufficient work/output caps before
packet allocation.

Validation checks exact header/reserved/shape/work/extent and all materials
and point endpoints before CPU Volume or radiance allocation. CPU reference
reconstructs normalized origin0/cell1 Volume and calls existing
Transport.Solve; no new solver. Active sub-Q8 sun energy all zero is
explicitly unsupported, not silently dropped.

## Result BGR1, version 1, little endian

Exact header72. Offsets 0 magic BGR1; 4 header bytes72; 8 total;
12/16/20 dims; 24 cells; 28 bounces; 32 exact required work; 36 zero;
40..71 SHA256 of complete exact BGI1 bytes. Payload 12B/cell: u32 Q8
R,G,B in the same order. Max393,288B. CPU reference rejects insufficient output
cap before creating solver state; result writes directly into a fresh owned
buffer. ValidResult checks complete extent, exact request digest binding,
all channel ranges and zero radiance of solid cells. **A shape-valid altered
air sample is accepted: structural validation does not authenticate
computation.** Actual GPU parity needs exact bytes versus the CPU reference
on independent fixtures.

## Actual focused proof

Official Wang 1.0.11 Apple ARM64 stock0: strict0 (86 functions,4 modules),
Source VM/WBC/native each 3/3, no unsupported. Independent struct/geometry
maintainer oracle: python3 -I tests/fixtures/RealtimeGiWireOracle.py
(Python not a runtime dependency).

- Request 264B SHA256 e41f1d40c270ae0c9269589382f7b48623247df72c0096dc16acbfe101784f55
- Result 396B SHA256 9be46eb0e054b9648db68487bed073fb349037786d79c27ae12b1f600af5295f
- Work729, independent 3×3×3 center point + unshadowed sun + solid corner.
- Second source fixture, 75 cells, non-axis shadowed sun and fractional point:
  exact result channels every cell versus original full Solve.
- Malformed request magic/work/count/reserved/point/direction/material/extent,
  output cap, digest/radiance/solid negatives; proof deliberately includes
  structurally valid altered air sample and unchanged original packet bytes.

Raw SHA256 strict e3b2f1591ab00f18a607cb4a00017579026e7098b439ea52dc984ff98656aba7;
Source 84748fcc3082406dc0b90de6f57b1e0e0fab4f4fb52f6bcf10de33d3aea26d97;
WBC ce4ed8abc5110f5d9b75e9b148fc8fbf5ffb85de650871c88a46177421c9f3a2;
native 47b6ec4ebea58bfe9ed76684560bcc569d66e2941a2b3cdf32223f42cc3113f2;
oracle 880c535f4e0bdeaf37c198aba2145d0c8b426c6e2631d789549ba9c07978d012.

## Future typed GPU operation (not implemented here)

Wang 1.0.11 has typed GUI surface/texture methods but no typed compute
dispatch, so CPU texture upload is not GPU GI. Future operation-specific
provider must validate BGI1 before allocation/dispatch, own request/work
buffers until fence terminal, prohibit forged/foreign handles and
generations, and produce exact BGR1 with request binding. Bounded
one-in-flight-first profile, explicit provider/queue admission,
poll/fence/readback/close, no implicit CPU fallback. Closing a live ticket
retires resources only after real provider fence; no fake cancellation or
hardware-success marker. Independent exact integer kernels and actual
target readback/parity still needed. High-scale sparse cache, async generation
handling, backend qualification/live physical frame rate are separate.
