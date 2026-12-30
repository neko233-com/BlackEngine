# Reuse the admitted Canvas particle records

Development source, Wang 1.0.11 / BlackEngine >=0.5.0. This supersedes
the initial opt-in double particle-slot scan in
[Canvas PixelQuads](canvas-pixel-quads.md); old exact qualification there
is historical evidence. Default constructor API, vertex pipeline, renderer,
wire ABI and GPU provider remain unchanged. Existing default general painter and
FeedParticles bodies are byte-identical; no dummy BPI packet/builder or
added default object/list/byte allocation calls. Two scalar counters are
initialized in the existing owner. No allocation or timing claim beyond
this source boundary.

The exact same bounded PixelQuads admission (one unit-scale layer, up to
64×64, 128 elements, 64 visible quads and 512 visible pool slots) validates
and solves existing layout before Batch effects. The sole existing BPI1
builder scans visible particle pools once, then finishes privately and
returns the detached used-prefix. A bounded per-element 8-byte range
(start record+1, count; absent zero; zero-visible explicit) preserves order.
The owner validates header/dimensions/generation/extent/count, exact
ordered source spans and source/slot/blend/record/clip bounds and whole
ordinary+particle coverage before BeginRetained. No caller packet,
external authority, reconstruction of particle curves or concurrent
owner mutation claim.

The opt-in replay walks the same existing layout painter order and
emits ordinary solids and admitted particle integer records through
the existing BatchQuad/BatchTintedQuad and retained quad cache. Updates
the same particle cache/Remember metadata and hit authority; no second
particle-slot/curve loop and no CPU vertex/vertex DrawBatch publication.
It still traverses elements, validates records and constructs bounded
admission scratch/detached packet; no zero-copy or zero-allocation claim.
Successful exact frame publishes PixelScannedSlots() (actual BPI
scanned pool capacity) and PixelEmittedRecords() (actual emitted
particle records); live invalid admission invalidates old reference
without changing prior batch/frame/counters. Default owners remain zero
at these opt-in counters. No default route migration.

## Actual small synthetic qualification

Official Wang1.0.11 Apple ARM64 CWANG=0 strict ownership new972/36,
isolated private counters-only baseline969/36, prior exact PixelQuads
970/36 and prior default reference967/36, zero diagnostics. New2 +
private baseline2 + prior quad3 + prior default2: 9 Source and9 native
(18 actual, zero failed/skipped/unsupported). No WBC repeat: prior linked
mandatory initializer preparation block remains held. No new GPU
execution or visible render/device.

Independent experiments/CanvasPixelPreview/PixelAdmissionReference.py
derives full CMP1 records and complete 8×8 RGB images with separate
integer painter reference. Actual current mode and separately configured
ordinary CPU default owners matched all four exact packets and hit/order;
actual default CPU reference images matched all independent RGB192 bytes. The private prior fda370b8
baseline is instrumented only to count actual preflight scans and each
iteration of the former FeedParticles slot loop, and uses the same
assertions plus visit counts; its modified source is not published.

| Tiny cohort | Prior actual BPI + feed slot visits | Current actual BPI slot scans | Emitted particle records |
|---|---:|---:|---:|
| Mixed two one-slot effects | 2 + 2 = 4 | 2 | 2 |
| Sparse visible capacity64 (slot63 active), zero-visible capacity32, hidden capacity64 | 96 + 64 = 160 | 96 | 1 |

This is an actual bounded slot-visit observation, not elapsed time,
allocator/RSS, FPS or production throughput. Sparse 40% fewer slot
visits; new replay visits the one emitted record, not another 64 slots.
Hidden effect not scanned. Reordering and moved clipped pixel produce
exact independent bytes, repeat unchanged retains 4/3 pooled quads with
zero quad rewrites respectively. Wrong expected frame, aggregate quad cap,
scan cap, fractional bound refusal preserve prior frame/counters and
old active payload; exact retry succeeds.

| Fixture | Complete CMP1 SHA-256 | Complete RGB SHA-256 |
|---|---|---|
| mixed-front | f06602f835da4c32b0c8ee10b978d5e4618b530e3a5af53d3655002f1270199f | 4414c671c6ac8c219b4b221c0c4da098bb33b23e43d6c0a5b6929ec223ae0282 |
| mixed-back | c5e94c2ea90f8e576118e2df1065553cfaaa2d0c912c9b8ed21634957433f5ae | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |
| sparse-front | 06a3d3784de1f7315bf43e9aad1d56311fd4c5ce60b8ecb53324aa5d2ea50551 | 7f85e7622ebee361986de255ca62b965f9eb3cdfb411ffb5710478d1fc389bb4 |
| sparse-moved-back | 410ae3d79cfb9dd368a1a9e3659bda78c5f7604053f2a441b428af84df3b3b0f | f8a22ecd4cbb657831eeaef1440244efc6384ce51e19224b2e24a1ae2b644f43 |

Both initial maintainer runner guard errors were SHA transcription
mistakes in separate sparse RGB pins (before any Wang process).
Exact oracle output was retained and not repeated, corrected final
runner programmatically derived all four pin lists, checked plan lengths
168/168/136/136, RGB192 and SHA64, recomputed complete
hex digests, and matched exact test literals before Wang. No product,
test or oracle changed. Raw oracle SHA256
33d3f02efdf5e762087876dab773e1572528f3a42104c90167f6de129ad68e9b;
initial guard records 2a60a17cbc2b09a441d89d0e81a0be2f1c98798c96dcfa79cf2a6ac92eea78b2
and b0a716341f61c06746ae405b3d0343063fa1ec58a9dca4ab8449bf7fb3ccf8ee;
actual receipt e25117991e8bce657ba8888a39b6d75552e70cf03e4dd056c6696ee980e1d53a.

Prior maintainer M4 proof used the exact mixed CMP1 packets on its pinned
previous source; it is not a new hardware run of this mode. No platform,
ordinary GPU renderer, production FPS or general performance claim.
