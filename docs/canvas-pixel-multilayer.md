# Explicit bounded same-target Canvas layers

Wang1.0.11 (CWANG=0), BlackEngine >=0.5.0. The existing explicit
`CanvasNewPixelQuadsBounded` owner now admits one to four enabled layers
on the same target. All layers must have stable insertion identity, the
same admitted dimensions and mode, unit scale and zero origin. Parent
links must stay within their own layer, point to an earlier node, and
pass existing structural preflight before Layout, BPI or retained writes.
The existing 128-element/64-effect and1024-quad/8192-scan bounds are
unchanged. Default Canvas and the original tiny PixelQuads constructor
remain unchanged; the latter still admits one layer only. BPI1 and Batch
source/wire unchanged.

`CanvasSetPixelLayerOrder(sys,canvasId,sortingOrder)` is available only
for the bounded quad-only owner; valid changes mark layout dirty, no-op
order keeps existing state. Existing Canvas Layout SortingOrder and
stable insertion tie, hierarchy/sibling ordering, and hit test are the
sole authority. No separate sorting, per-layer renderer, default mode
toggle or arbitrary cross-target composition introduced. Existing
`CanvasAddCanvas` remains unchanged; incompatible additions are refused
by explicit pixel admission before retaining.

## Actual scoped test

Official Wang1.0.11 Apple ARM64 strict zero diagnostics: new and prior
scalable977 functions/35 modules, direct988/36, prior quad983/36.
New2 + prior scalable2 + prior direct3 + prior quad3 each Source/native
(20 actual cases), all passed. Prior linked WBC preparation refusal
remains held, not rerun or claimed.

Three own 8×8 real layered mixed painter orders: five records (three
ordinary plus alpha/additive particles), five ordered runs, two scanned
slots, direct zero CPU vertices/batches vs separate ordinary20 vertices.
Independent integer oracle matches each entire direct CMP1 packet200
bytes and actual ordinary CPU complete RGB192. Tie by insertion then
sibling change then sorting-order change produces actual hit2→1→0.

| Order | CMP1 SHA-256 | Complete ordinary CPU RGB SHA-256 |
|---|---|---|
| tied layers | c29e09d70832e4851569401746bd8abd0d0ba35733a48ce2c702d0cdf6e43b8a | ace45ff670fa3fe047722ed3a126e6324488d58f2f4a56bfae73d598fb9f139c |
| sibling reorder | b9eab68e538edcd60134e5d9f21f7c3cea1178ce10e35c952641207dcadc516f | 8882b003d6fa99a3de83c70be97b04bb16d8210b94323d5db3e604435d4d7a27 |
| layer sorting order | 38b439716bfe9c4edd23df5574ccd5278852a5193eaffb39ccc13f154c8b1c72 | 689b2dbadaf45a02ea47cd182aef610811a0e133dde9055bdb361dc3445acfc2 |

Four compatible layers (two empty) accepted, fifth refusal. Disabled,
different dimension/scale/origin/mode, cross-layer parent, old tiny
multiple layers, foreign/default order setter and invalid id refuse.
Prior published frame/quads/counters preserved and restored valid packet
matches old used payload. Raw scoped actual receipt SHA-256
`c85d2c9b74a0ce2527f2f79e1ceafd61eaf44c1f14fa0a9df09b02f9934dfc72`.

Counts are fixture-specific, not FPS/throughput/allocation/RSS. No general
multi-target rendering, textures/glyphs/models, physical display, new GPU
proof, deployment or default renderer performance claim.
