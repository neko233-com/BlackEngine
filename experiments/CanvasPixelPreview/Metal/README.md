# Mixed Canvas pixel-instance Metal preview

Maintainer-only, opt-in own synthetic target proof; not imported by the engine.
Wang 1.0.11 (CWANG=0), BlackEngine >=0.5.0. Exact CPU reference source
`b5c998cb0dc2765e5d19692bfbd7f9a8b71d6059`. The driver constructs real
CanvasSystem parent/child elements and renders its ordinary CPU reference,
then builds the checked CMP1 packet from the prepared batch and BPI1 ranges.
It reverses sibling order and checks the actual hit target before emitting
each detached plan and complete reference RGB. The independent existing
Python oracle checks every packet and all RGB bytes. No new shader copy:
the exact prior ParticleMetalPreview shader is reused.

The developer-only native host validates the exact shader, both CMP1
packets and complete RGB reference before creating a Metal device. It copies
the record prefix after the 40-byte header into a 32-byte-stride instance
buffer, preserves every ordinary solid draw and consecutive same-source
particle run in painter order, generates six vertices per instance on the
GPU, and selects straight-alpha or additive blending. It renders to own
private 8×8 RGBA8Unorm targets, then blits to a 256-byte aligned row buffer
and requires actual terminal command completion without error.

## Actual

Official Wang 1.0.11 Mac ARM64 strict ownership 946 functions/36 modules,
zero diagnostics; driver and independent reference exact. Apple M4 real
offscreen Metal 2/2 complete RGB192-byte outputs exact; all 64 alpha bytes
per target equal255 and row padding unchanged zero. Both orders have 4
records (2 ordinary +2 particle), 4 ordered draws, and 0 RGB mismatches/
maximum channel delta0.

| Scene order | Actual Canvas hit | Complete RGB SHA-256 |
|---|---:|---|
| front | 1 | 4414c671c6ac8c219b4b221c0c4da098bb33b23e43d6c0a5b6929ec223ae0282 |
| back | 0 | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Same-size altered shader and CMP1 packet both return2, SHA refusal, no
device stdout, before GPU construction. Exact verifier used in this run:
see ActualReceipt.json for pinned compiler/source/probe/raw hashes and
actual stdout. No physical display, screenshot, arbitrary app or user data.

## Reproduce (developer only)

```sh
python3 experiments/CanvasPixelPreview/Metal/VerifyCanvasMixedMetal.py \
  --repo-root . --wang /absolute/path/to/official/wang \
  --output /absolute/path/to/new-owned-scratch --run-own-metal
```

Requires Apple ARM64, official exact Wang binary, Python and developer Metal
SDK for this experiment only. Verifier materializes pinned readset into a
fresh owned directory, fails closed on changed source/compiler, and bounds
each subprocess. No default runtime C compiler/tool dependency.

The actual Canvas CPU reference still constructs 16 pooled CPU vertices
in each frame. This proves ordered pixel parity, not production batching,
allocation/throughput, FPS, general Canvas/GPU integration, deployed
provider or visible rendering. Unsupported texture/glyph/model/spine and
fractional cases remain outside this developer cohort. Prior linked WBC
mandatory initializer preparation failure remains held, not rerun.
