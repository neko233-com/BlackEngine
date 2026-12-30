# Direct admitted Canvas CMP1 Metal preview

Maintainer-only, own synthetic offscreen target proof. Wang1.0.11 (CWANG=0),
BlackEngine >=0.5.0. Exact public product source
`8eeff4576a1fdd624daad140372fa0c94638cfc8`. A separate ordinary CanvasSystem
produces the actual CPU CanvasRender reference; the independent quad-only
owner calls the explicit CanvasPreparePixelPacket API and emits its detached
admitted CMP1 directly. No Preview.Build, second particle slot scan, or
ordinary vertex DrawBatch in the direct producer. Each mixed frame checks two
scanned slots, two emitted particle records, zero CPU vertices and zero
vertex batches; the separate ordinary reference still builds 16 vertices.
Both owners agree on actual frame and hit target after sibling reordering.

The verifier reuses the exact existing public independent CanvasPixelReference,
CanvasMixedMetalManifest, CanvasMixedMetalProbe and ParticleInstances shader.
It verifies all pinned source bytes before effects and compares both complete
168-byte CMP1 packets and 192-byte RGB references to the independent oracle.
The existing headless native host verifies pins before device creation and
preserves the four ordered ordinary/particle instance draws, using six
vertices per instance, straight-alpha/additive blending, private 8×8
RGBA8Unorm targets, a 256-byte aligned blit, and real terminal completion.

## Actual

Official Wang1.0.11 Mac ARM64 strict ownership 967 functions/35 modules, zero
diagnostics; emit/oracle/compiler exit0. Apple M4 offscreen Metal 2/2 exact
complete RGB192 bytes, all 64 alpha bytes per target 255, padding zero and
actual completed command without error. Both orders: four instances (two
ordinary, two particle), four ordered runs, zero RGB mismatch and maximum
channel delta0.

| Scene order | Actual hit | Complete RGB SHA-256 |
|---|---:|---|
| front | 1 | 4414c671c6ac8c219b4b221c0c4da098bb33b23e43d6c0a5b6929ec223ae0282 |
| back | 0 | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Both same-size tampered shader and packet refuse at pre-GPU SHA validation,
exit2 with no device stdout; genuine combined run exit0 and terminal two
fixtures exact. See ActualReceipt.json for exact source/compiler/raw
fingerprints and actual Metal stdout. No new shader or host duplicated.

## Reproduce (developer only)

```sh
python3 experiments/CanvasPixelPreview/DirectMetal/VerifyCanvasDirectMetal.py \
  --repo-root . --wang /absolute/path/to/official/wang \
  --output /absolute/path/to/new-owned-scratch --run-own-metal
```

Requires Apple ARM64 and exact official Wang binary, Python and developer
Metal SDK only for this experiment. The verifier materializes the exact
readset into a fresh owned directory and bounds subprocesses. The product
has no added default runtime C/compiler/provider dependency, and no display,
screenshot, user data, general GPU Canvas, deployment, allocation,
throughput, FPS or physical platform claim. This is the exact bounded
integer opaque-solid/particle cohort only. Previously held linked WBC
mandatory initializer preparation remains outside this proof, not rerun.
