# CMP1 developer mixed Canvas pixel reference

Explicit developer-only reference adapter, not imported by default Canvas/
engine runtime. Uses exact current canonical Canvas source
`b52c32070337b447c264e5827cd465911daa9927` and existing pure BPI1 source.
Wang 1.0.11 / BlackEngine >=0.5.0.

The **existing** `CanvasRender` prepares and paints its ordinary CPU batch.
`CanvasPixelPreview.Build(sys,width,height,frame,maxQuads,maxScans)` reads
that current prepared frame without changing CanvasSystem. It checks one
enabled unit-scale zero-origin integer canvas (max64×64), at most64 active
quads /128 elements and capped source scans, current frame/layout/paint
state, unique painter element order, explicit particle cached range
frame/start/count and source identity. It regenerates each certified
particle range through the existing BPI1 builder and compares each
exact clipped rectangle, packed RGBA, alpha, additive flag and actual
element source ID against the active existing Batch quad. It retains
ordinary solid opaque panel/button quads between these exact particle
ranges, not inferred particle identity from colors or atlas. Ordinary
draws are tagged separately, no coalescing/reordering across intervening
ordinary UI. Corrupt/stale fractional, unsupported visible element,
texture/glyph/picture/marks/model/spine, excessive capacity/work
or invalid input fail closed before returning any output.

This is a detached developer packet/reference, not an alternate optimized
Canvas traversal. The existing CPU path still builds all original vertices;
the mixed proof actually verifies four quads and **16 existing CPU
vertices** in the synthetic frame. No performance, allocation/RSS,
default renderer or hardware claim from this CPU result.

## CMP1 reference-only wire

40-byte little-endian header: CMP1 magic, width, height, total count,
particle count, ordinary count, run count, stride32 (u32 at4..28);
positive existing prepared frame i64 at32. Exact 40 + 32×count bytes.
Each 32-byte record has the BPI1 GPU rectangle/index layout; ordinary
opaque records explicitly use slot/source sentinel 0xffffffff, flag0.
Verified particle records are copied unchanged from BPI1; ordinary
records are not BPI1 particle identities. One reference ordinary draw
per ordinary record; contiguous same-source/blend particle records
retain their own runs. This is not a shipped host/wire, raw handles or
a claim of authentication of arbitrary caller-mutated state.

## Actual tiny reference

Official Wang1.0.11 compiler SHA256
`da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`,
Mac ARM64 CWANG=0, private empty PATH/home/sandbox. Strict947 functions/
36 modules with zero diagnostics; 2 Source VM + 2 native original
developer fixture executions, zero failed/skipped/unsupported. WBC not
repeated for this developer reference: the current canonical Canvas
linked fixtures already report mandatory global initializer
`E_WBC_INCOMPLETE` at preparation (zero tests executed, see particle docs).

The actual 8×8 Canvas includes ordinary blue back + alpha red child,
ordinary green front + additive blue child. Existing sibling reorder
reverses subtree order and changes the actual hit target from front1 to
back0 without particles taking input. Both complete CMP1 plans and
actual existing CPU Canvas RGB192 bytes match an independent
hand-authored rectangle/integer blend oracle exactly.

| Current order | Frame/hit | CMP1 SHA-256 | RGB192 SHA-256 |
| --- | --- | --- | --- |
| back/particle/front/particle | 1/1 | f06602f835da4c32b0c8ee10b978d5e4618b530e3a5af53d3655002f1270199f | 4414c671c6ac8c219b4b221c0c4da098bb33b23e43d6c0a5b6929ec223ae0282 |
| front/particle/back/particle | 2/0 | c5e94c2ea90f8e576118e2df1065553cfaaa2d0c912c9b8ed21634957433f5ae | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Actual negative controls: stale frame, insufficient quad/scan cap,
corrupt cached range, NaN rectangle, fractional particle and an unsupported
visible image element return no plan; existing reference render/hit
state not changed by Build, retained previous packet. The exact CPU
reference raw receipt SHA256 `324222272004e240818d3976efbc4b49d0eb9985ad53ca9e4cdab48696536dcc`.

The independent Python fixture is developer-only. No GPU/device/physical
display, unknown glyph/image/model paths, general Canvas renderer,
default runtime or performance claim. Separate real Metal proof follows.
