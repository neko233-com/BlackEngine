# Explicit one-to-one Canvas texture packet

Wang1.0.11 (CWANG=0), BlackEngine >=0.5.0. Explicit
`CanvasNewPixelTexturedQuads(w,h)` + `CanvasPreparePixelTexturePacket`
uses the bounded existing Canvas layer/layout/painter/hit and BPI1
particle authority. It is a separate constructor-only profile, not a
default toggle: ordinary vertex drawing and CMP1 old packets retain their
prior paths; a texture owner cannot prepare CMP1. Same 1–4 compatible
layers, 128 nodes/64 effects, ≤4096 dimensions,1024 quads/8192 slot visits.
Only one-to-one integer source/destination straight RGBA8 images are
admitted, white image tint only. The full original layout rect has exact
texture width/height, and the clipped destination maps to checked source
offsets. At most four unique bound images (including hidden), each 1–64
pixels per dimension and exact width×height×4 bytes, ≤65536 total. Hidden
images skip visible records/payload. No glyph, scaling, arbitrary texture,
external packet authority or texture upload. No per-frame default dummy
allocation. Image metadata-only retained quad has no picture pin,
CPU vertex, vertex DrawBatch or retained texture bytes in Batch; detached
bytes are copied from validated owner input before beginning retention.
Caller mutation of the packet does not mutate owner pixels or later packet.

## CPT1 (separate from CMP1)

Little-endian fixed header48: magic CPT1 (4), width,height,total record
count,particle count,solid count,visible image count,ordered run count,
record stride48 (eight u32), frame i64 at36, texture payload bytes u32
at44. Records48: existing first32 coordinate/RGBA/slot/source/blend
carrier, kind u32 (0 solid,1 particle,2 image), texture index u32 (all-ones
sentinel for non-image), source X and Y u32. Image white RGBA, slot
all-ones, source element id, ordinary alpha blend; non-image kind fields
retain existing sentinel/particle semantics. Then one16-byte texture
table entry per visible image in painter order: width,height,payload-
relative byte offset,byte length (u32). Contiguous exact straight RGBA8
source bytes including hidden RGB in alpha0 texels. Each visible image
is its own ordered run; no unproven dedup or painter regrouping.
Max logical packet48+48×1024+16×4+65536=114800 bytes (not a maximum
stress test). Existing ordinary CPU exact same-size Picture uses straight
alpha0 skip/255 plot/partial Image.Blend integer floor; ordinary particle
RasterSolid uses its distinct nearest +127 policy. No standard GPU blend
parity assumed.

## Actual scoped test

Official Wang1.0.11 Apple ARM64 strict zero diagnostics: texture986
functions/35 modules, prior multilayer/scalable985/35, direct996/36,
quad991/36. New3 + prior multilayer2 + prior scalable2 + prior direct3
+ prior quad3 each Source/native =26 actual cases, zero failures,
skips or unsupported in those modes. Prior linked WBC preparation
remains held, not rerun. Two real tiny 8×8 mixed painter orders, three
records (solid/particle/image), three runs, exact 256-byte CPT1 and
actual ordinary CPU complete RGB192 matches independent integer oracle,
hit1→0, one scanned slot, zero direct vertices vs ordinary12. The image
is 4×3 with left crop, alpha0/128/255 and hidden texel RGB; source offset
1,0 retained, source+caller packet mutation detaches. Hidden image emits
no payload (144-byte two-record packet). Stale frame, record/scan limit,
bad byte length, scaling, tint and fifth image refuse; prior frame/
quads/counters preserved, recovery exact. Direct metadata invalid source
offset refuses before cursor/quad pool write and cannot finish.

| Order | CPT1 SHA-256 | Complete ordinary CPU RGB SHA-256 |
|---|---|---|
| image-top | e9cb4afe7d31934b8a08f07f2d854110a5f6a471411a4cc9636ccc6ca637f7c7 | 2598cf83bfe48f912aeeab71800796db19b73d839738a237f33d4868f2e43ded |
| back-top | 1964dde39cf7edf9cfaade13f12852ff3424b9af3066841e17bdcf1a23f3d14c | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Initial strict zero and Source2/3: independent oracle had used particle
nearest rounding for image partial alpha. Corrected only independent
image floor and one expected RGB hash to match existing CPU Image.Blend;
both packet pins and production bytes unchanged, initial raw retained.
Final receipt SHA-256
`ccdb9472fa8d022e207e6151753e12ca7af53de9eb66687335fda0561e2dfb80`.
No new GPU/provider, physical display, general texture filtering, glyph,
default rendering, allocation/performance/FPS or deployment claim.
