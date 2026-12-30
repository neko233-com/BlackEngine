# Coarse directional-to-fine face transport

`Transport.SolveDirectional` is an opt-in exact source witness for one coarse volume (level1–30). It uses the existing transport's same `Ray`, `Bounce`, and `SolvePrepared`. The final bounce's input field stays in the existing three preallocated scalar buffers, and directional publication records that exact selector (−1 for first bounce), positive current owner generation/geometry/light and signed logical anchor. The ordinary exact scalar/cell witness storage records the actual coarse environment and occupancy, not a revision/hash alone; no fourth full transport field, no duplicate solver, and no false progressive reuse. Successful ordinary `Solve`, `SolveBoundary`, or `Advance` invalidates the directional source; failed preflight preserves it. Active point/sun unsupported in this initial directional crossing cohort.

`FillBoundaryFace` checks an unsealed entire unset fine face at the exact immediately finer level and same current generation/geometry/light. Every outside fine cell is mapped by signed floor divide-by-two to the containing coarse cell; checked relative coordinates must be in range and actual coarse air. Any occupied coarse start, outside mapping, changed source/current owner identity, missing/partially filled face or insufficient work refuses before allocation or destination effects. The exact source witness is compared once per batch, not per ray. One bounded scratch `List<int64>` (face size) receives actual directional rays using the exact coarse previous field, then `PopulateFace` verifies all entries and fills atomically. No isotropic averaged probe is substituted for directional energy. `RayWorkBound = face cells × ray steps`; independent linear exact source-witness and face-mapping scans are disclosed, not hidden ray budget. No cross-level direct point/sun visibility, arbitrary coarse/fine geometric equivalence, world-scale performance, GPU or rendered scene claim.

The plane/level mapping is piecewise constant, not interpolated. The caller/coordinator supplies coherent logical level/anchor and the mapped local volume lattice (including correct rebasing between logical and physical origin/cell size); this stage checks exact local physical source bytes/identity and logical mapping but does not mechanically authenticate external world-coordinate correspondence. Current owner generation pins all coarse/fine geometry/light authority; a stale caller cannot be made safe by pretending external scene identity is known. The complete local fine boundary still requires sealing against its own exact occupancy/sky witness before solve.

## Actual controlled proof

Independent `scripts/RealtimeGiDirectionalReference.py` tiny tuple-grid reference: 125 coarse cells, first-pass actual incident-side Q8 171, second-pass average197 but true outgoing direction1184. Two adjacent fine cube face seams share exact containing coarse cell: directional samples 0/1184/1184, fine centers197 where admitted; added black wall gives dark. Separate refusal controls cover stale owner/geometry, huge logical outside mapping, wrong level, occupied coarse start, unchanged destination on failed work and successful ordinary history invalidation. The 3 prior boundary and 10 prior transport tests remain unchanged.

Official public Wang1.0.11 Mac ARM64 stock0 compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`, empty PATH. Strict ownership zero for directional/boundary (86 functions,3 modules each), transport (93 functions,3 modules). All 2 new and 13 unchanged prior tests passed each Source VM, WBC, native: 45 total, no failures/skips/unsupported. All six command stderr streams empty. Exact raw stdout SHA256:

- Directional/boundary strict: `ca958633d55a3b6a007a0a10f8dd4a07011beaa27f70902bb1c0ce4fd821ec1a`
- Transport strict: `415d724a54fbfd36bed41e3e60a3fe3bb55201c49dbc99d5b4ebb38cee8fec53`
- Source VM: `1bf3886ec643b6239cb88419644fda15b25b227b491de0ea9619a80d93858c73`
- WBC: `158efef744a186ccb954a0f8482fb93893607b3a4f4f7f97aa2eb50706151e51`
- Native: `9e79f27d67b92f279bf06b08e9259655e9a78021c262f35756fd6fd4eb32de1d`
- Independent oracle: `2541c82e3360f93e65eec2bbefbc6720b8de163c554728326acd213f058c1b4f`

This is an exact bounded original CPU reference, not a claim of arbitrary multi-level lighting continuity or a real-time renderer.
