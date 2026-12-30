# Certified cross-tile geometry lattice

The original PrepareChecked/StageEntering/ReplaceDirty inside-only
operation remains unchanged in admission. Separate PrepareTileChecked
and StageEnteringCrossing/ReplaceDirtyCrossing admit a conservative
crossing cohort only: exact origin-zero, unit-cell 8³ grid, transformed
tile-local vertices on Q8 within ±8192 cells, extent ≤2048 and
subdivision count n=ceil(2×extent) either zero or power of two ≤4096.
The original Volume.Triangle barycentric samples then have dyadic
products with denominator at most 2²⁰ and magnitude far below
binary64's exact integer numerator capacity. Integral tile translation
preserves these samples and floors; Index excludes cells outside the
actual tile. No polygon clipping, resampling or alternate voxelizer.
The caller must supply the same geometry translated by exact integral
tile offsets; the local authority does not authenticate a global
scene or automatically partition it. Non-Q8/non-dyadic crossing,
unqualified dimensions, excess extent, sample budget and invalid
source all refuse before stage mutation.

Actual synthetic transformed emissive cube crosses the shared x=8
boundary of two tiles. All 1,024 cells (two 8³ tiles and the existing
16×8×8 whole-stage reference) agree with an independent analytic shell:
integer x6..10, y/z3..5 with at least one face coordinate; exact 8
occupied cells at each adjacent seam column. Includes stale/invalid
dirty stage, unchanged prior stage revision, and ordinary inside-only
refusal for crossing. This is certified initial crossing geometry,
not universal arbitrary binary64 crossing, a general rational clipper,
cross-level lighting, or visible/GPU rendering.

## Controlled actual Wang 1.0.11 Mac ARM64

Exact official compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`. Strict ownership diagnostics empty; 1 exact cases pass independently in source VM, WBC and stock0 native (no unsupported). Raw stdout SHA256:
- strict: `5125e20a1767d1d861c507bcfb59807a22a6a914b6419a00dd68eb41751ee236`
- vm: `07f45325e83af79f779ef60290d728fd2cdd4b89612a76e1eda125272d67718b`
- wbc: `63c2074ac1a27dba8acad34ee0e2eedb9d755b3732449a9ff9caedadf9c484dc`
- native: `2ad86ff09559b1a117edae413d2189f6a7eee0a9364475f5e491837bf848ea04`
