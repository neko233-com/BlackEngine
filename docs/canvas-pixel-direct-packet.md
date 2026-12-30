# Explicit direct Canvas pixel packet

Development source, Wang 1.0.11 / BlackEngine >=0.5.0. Separate opt-in
on the existing bounded CanvasNewPixelQuads owner. The ordinary Canvas
and Batch APIs, default painter and FeedParticles bodies remain unchanged.
CanvasPreparePixelQuads keeps the already-qualified admission/replay path
without constructing an additional mixed packet; only the explicit
CanvasPreparePixelPacket(sys,expectedFrame,maxQuads,maxScans) produces
the detached source-local CMP1 packet. No new default allocations or
provider/ABI/default renderer are added. This is not a stable external
wire or generalized Canvas compositor.

The same sole local BPI1 admission scans visible pools once, validates
exact frame/ranges/clip/order/source/slot/color/blend, and preflights
ordinary supported rectangle geometry and aggregate caps before Batch
effects. The direct packet fills one exact 40+32×count byte owner-local
buffer before BeginRetained, copying each admitted contiguous particle
record span and writing exact ordinary RGB/opaque/solid sentinels in the
existing layout painter order. Explicit run count: one per ordinary
quad and one per nonempty admitted effect (uniform blend and exact
source identity); empty effects add no records/runs. The header binds
dimensions/counts/stride/frame; particle/ordinary cursors and bound are
checked. No caller-supplied external packet or source bypass. The same
existing restricted replay commits retained quads via the sole Batch
authority. Return the completed detached packet only after successful
same-frame batch and counter publication; stale/unsupported/cap/fractional
refusal returns empty and retains prior batch/frame/counters as before.

Geometry remains the existing tiny supported 1–64px each dimension,
128 elements, 64 quads and 512 visible input slots, one unit-scale
origin-zero layer, only panel/button/group/particles. No picture/image,
glyph/text, model/spine, focus/scroll marks or fractional geometry. This
path copies a bounded packet, still uses existing quad pool and traverses
elements. No second particle slot/curve scan in the producer, no CPU
vertex/vertex DrawBatch in mode, but no zero-copy, allocation/RSS, elapsed
time or FPS claim. Developer independent Preview.Build still performs
its own verification scan only for proof, not part of the direct producer.
Existing default CPU reference still owns its actual raster output.

## Actual

Official Wang1.0.11 Apple ARM64 CWANG=0 strict ownership direct980/36,
prior admission977/36, prior quad975/36, zero diagnostics. New3 + prior
admission2 + prior Quad3 each Source/native (16 actual, all pass, no
skips/unsupported). Prior linked WBC preparation block held and not rerun.
No new GPU invocation; previous maintainer M4 proof was pinned older source.

Actual direct packet, independently configured ordinary CPU owner and
read-only independent developer Preview.Build match five exact ordered CMP1
packets. Actual ordinary CPU RGB192 images match independent full reference
for both mixed orders, sparse high slot63 + zero-visible/hidden/moved clip,
and empty. Hit tests exact both modes. Direct result caller mutation leaves
retained quad/reference bytes and later packets unaffected; prior detached
result retained across reorder/retry. Stale expected frame, aggregate cap,
scan cap and visible fractional refusal return empty without publication;
exact retry restores same painter bytes. Repeated same output reuses prior
4/3 quads with zero rewritten, empty has count/runs/particles/ordinary0
and exact frame header. Product counters remain2/96/32 scanned input
slots for mixed/sparse/empty, emitted2/1/0 respectively; no timing inference.

| Fixture | CMP1 bytes | Complete CMP1 SHA-256 | Complete RGB SHA-256 |
|---|---:|---|---|
| mixed-front |168| f06602f835da4c32b0c8ee10b978d5e4618b530e3a5af53d3655002f1270199f | 4414c671c6ac8c219b4b221c0c4da098bb33b23e43d6c0a5b6929ec223ae0282 |
| mixed-back |168| c5e94c2ea90f8e576118e2df1065553cfaaa2d0c912c9b8ed21634957433f5ae | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |
| sparse-front |136| 06a3d3784de1f7315bf43e9aad1d56311fd4c5ce60b8ecb53324aa5d2ea50551 | 7f85e7622ebee361986de255ca62b965f9eb3cdfb411ffb5710478d1fc389bb4 |
| sparse-moved-back |136| 410ae3d79cfb9dd368a1a9e3659bda78c5f7604053f2a441b428af84df3b3b0f | f8a22ecd4cbb657831eeaef1440244efc6384ce51e19224b2e24a1ae2b644f43 |
| empty |40| 153e0599594261718026132cbcfa4a98ecbe3bafeda2861ec88bcd0ecb064316 | 5d89f056865052bcb89c910d2d62872e029fb273c3db03f8968a52a41593c1b5 |

Independent oracle PixelDirectPacketReference.py reuses the exact prior
PixelAdmissionReference.py four rows and adds one independent empty
header/full zero RGB. First four complete oracle rows checked against
prior exact actual output (SHA256 33d3f02efdf5e762087876dab773e1572528f3a42104c90167f6de129ad68e9b),
then five full byte lengths/digests and fixture literals checked before
Wang. Actual current oracle SHA256
58520cad159bcd1bf51ab981e3f2ee77a6e5a535eec839964546ecd01f17cf65;
raw receipt SHA256 c2a2a4c66540e6470afb573e01f2a482132a1e0b039cc51fd6e23c7ad11bc3d7.

No default GPU renderer, physical screen, general platforms, native
hardware or throughput claim. A separate explicitly opted-in synthetic
Metal proof on this exact source is a different qualification.
