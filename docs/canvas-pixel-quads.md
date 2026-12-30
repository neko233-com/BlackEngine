# Explicit Canvas PixelQuads owner

Wang 1.0.11 / BlackEngine >=0.5.0, development source. The existing
`CanvasNew`, `CanvasPrepare`, `CanvasRender` and ordinary
`BatchNew`/vertex-indexed `DrawBatch` remain the default. This is a
constructor-only opt-in, not a mode toggle or a renderer replacement.

`CanvasNewPixelQuads(width,height)` creates a separate one-layer,
origin-zero, unit-scale owner; admission is deliberately small (1–64 each
dimension, at most128 elements, 64 visible quads including ordinary and
particle quads, max512 total visible particle-pool capacity). Call
`CanvasPreparePixelQuads(sys,expectedFrame,maxQuads,maxScans)` with the
exact prior prepared frame (initially0). Successful preparation advances
that frame once; the retained quad cache is the authority, not an
ordinary vertex array or DrawBatch. The existing developer CMP1 reference
can consume these exact prepared quads. The pure BPI1 module is now an explicit CanvasSystem source dependency;
only the opt-in admission path constructs its scratch. No default caller
selects PixelQuads and no GPU provider is added. Ordinary CanvasPrepare/Render and BatchPrepare/Replay/Flush
return -1 on this mode; BatchBegin has no effect.

Preflight checks the supported group/panel/button/particles cohort, one
layer and bounded owner-generated hierarchy, no image/picture, text,
glyph, bar, model, spine, scroll, focus/press marks or other unsupported
elements. It checks bounded finite transforms, then refreshes the existing
layout cache as needed; only integer visible clipped rectangles and
exact BPI1 particle admission are accepted before any batch retaining or
quad write. The aggregate count includes ordinary solids and the BPI1
particle count. A stale expected frame refuses without changes. A failed
live admission leaves prior prepared quad payload/counters/frame intact
but invalidates current reference admission (paint_dirty); a completed
layout refresh may invalidate layout-specific cached ranges. This is an
owner-generated synchronous cohort, not a guarantee for arbitrary
mutation of existing public internal lists. No concurrent update claim.

The existing painter traversal, clipping, hit test and pooled Quad
submission remain the single authority. In PixelQuads mode Submit skips
four UiVertex writes and finalization never publishes vertex-indexed
DrawBatch. The existing particle cached-range shortcut is deliberately
disabled only in this mode, so admission validates current pool data
with BPI1 and the retained painter loop re-evaluates slots; ordinary
per-quad exact reuse still applies. This initial path can scan the same
particles twice and still allocate bounded BPI1 admission scratch and
pooled quads, not a zero-copy/zero-allocation or throughput claim.
Raw direct Batch pixel construction is not a public transactional Canvas
interface; hard64 pre-write guard prevents a new pixel owner from growing
its quad pool past64, and invalid/cap submissions mark fault so Finish
cannot publish that attempt. Discard a faulted direct owner; no rollback
of arbitrary direct writes is promised.

## Actual affected evidence

Official Wang 1.0.11 Apple ARM64 CWANG=0, strict ownership new fixture
964 functions/36 modules and prior unchanged reference 961/36, zero
diagnostics. New three and original two each Source/native, 10 executions,
zero failures/skips/unsupported. Prior linked WBC mandatory-module-global
initializer preparation refusal remains held (zero execution), not rerun for
these two fixture files.

* The same actual 8×8 Canvas front/back sibling painter order and hit
  targets1/0 produce byte-identical CMP1 plans from separate original and
  PixelQuads owners, independently pinned complete reference RGB192
  hashes `4414c671c6ac8c219b4b221c0c4da098bb33b23e43d6c0a5b6929ec223ae0282`
  and `689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2`.
* Each original tiny four-quad frame uses16 CPU vertices (vertex pool16);
  PixelQuads mode has zero active vertices/vertex pool/vertex DrawBatch
  and zero run rebuilds. Unchanged repeated frame reuses all4 quads,
  zero quad writes. Legacy render/replay refuses and does not change the
  original RGB target. No timing or FPS inference.
* Wrong frame, aggregate quad/scan cap, visible fractional particle,
  unsupported image reject before batch publication. Retry restores exact
  payload; direct65 submissions cap pool64 and refuse Finish with frame0.
  The existing default reference retains all original assertions.
* Actual raw receipt SHA256
  `5dede9461fa8fd7080942138cfb1ea7bf117a16a4caad1c37f165815bb2c7225`.

Prior exact mixed M4 developer proof consumed the same CMP1 bytes with the
then-current CPU source and independently matched both complete outputs.
This new mode is CPU-qualified only; the prior device proof is not a
new runtime invocation on this changed source. No production GPU
compositor, physical screen, WebGL, Android, device or throughput claim.

## Original default regressions

The exact original UiBatchBlend six cases additionally pass Source/native,
strict106/6 zero. The actual WBC attempt refused all six before execution
(elapsed0, E_WBC_TEST_PREPARE/E_WBC_INCOMPLETE mandatory module global
initializer cannot be lowered); raw SHA256
`263fa1b009cbd13c26c5a3b09ce2721ee7a9ddc8fcd56c0e15aa677c9c2aefc4`.
No WBC success or execution is claimed.

Exact original UiBatchPrepare five cases additionally pass Source/native,
strict955/35 zero. Private test-entry-only canonical
aliases used official semantic preview/replay/apply: total seven accepted
plans (114 token spans across both fixtures). Official Prepare `batch`
alias refusal E_IMPORT_ALIAS_SCOPE raw SHA256
`58d05be58181dfba2207eda2ca95c239e7d2fc0cc6df756ef65d8d1c127e5a0c`
was retained. Narrow reviewed fixture-only fallback changed exactly
38 module token spans (one import plus37 calls to eight exact public
Batch APIs), preserving all eight ordinary `sys.batch` fields and all
assertions/literals. Remaining three aliases official only. No test body
or product workaround; the original two default fixtures are not changed
by this source stage. Prepare WBC was held/unattempted, not claimed.
Prior default Source/native cases plus new/reference cases:16 each mode,
32 actual executed. No broad engine, device or performance claim.
Final default raw summary SHA256 `8484212c1943b0f83b27211d69863f48c8e8259657ddb7cfdca508f61cb0c6d5`.
