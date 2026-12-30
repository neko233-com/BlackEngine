# Owner-local directional coarse cache (CPU reference)

`PrepareDirectional` uses the same normalized material/light volume builder as `PublishPacket`. It admits only the current committed scene and matching light revision, bounded level/anchor/steps/bounces/work, and no active local point lights. A successful change rebuilds one bounded snapshot and the actual transport prior-bounce field; an identical current configuration returns reuse with zero ray work. It never rebuilds material per face. A pending camera transaction blocks serving old faces; abort preserves the old committed state. Camera/material/light changes invalidate the directional revision; previously bounded owned storage may remain allocated until replacement. This is not a multi-level renderer, a general cross-level point/sun visibility solution, GPU execution, or a performance guarantee. Callers must provide coherent logical lattice scales/anchors and generation/geometry/light identities.

`FillDirectionalFace` uses that exact owner-local snapshot and checks revision, light identity and boundary authority before the existing previous-field face projection. The caller seals the fine boundary with its own exact Volume. Unknown, stale, out-of-volume or mismatched surfaces fail closed; no averaged irradiance replaces a directional witness.

## Actual scoped qualification

Official Wang 1.0.11 Mac ARM64 compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`, CWANG=0, isolated home and empty PATH. Both exact test graphs checked strict ownership: 163 functions, 6 modules, zero diagnostics. Three cases each Source VM, WBC and native (9 executions), zero failures/skips/unsupported; includes the unchanged two previous cache cases and one new synthetic two-level camera/dirty/reseal case. The independent tuple-grid oracle gives 1184 at the entering/retained emitter face, 1184 after moving one coarse tile, and 0 after removing that emitter, with budget 245760 for each fresh bounded solve. No external assets or physical GPU operation. `python3 scripts/RealtimeGiCacheDirectionalReference.py` is an independent maintainer oracle, not a runtime dependency.

Raw receipt SHA256:

- both strict check stdout: `20c70fbc21016fc612a6e9fa459c8b589006b79a73794cd18fe69537232fae1d`
- Source: `a31b1448a0c85a5f9515c63e4b92c0f3d1be362668c4e5eed965852aeb668163`
- WBC: `ee48d0acab1e6e970a81c9296166b3b2a0e1219411ccbb30b97e4f68e1995861`
- Native: `f4b34423af9bdee8c8088c6738de902b6cb4a78fac515af8fc92046d28b1fa8a`
- Oracle: `62d21a7af99490c9e816b6e5c74311a95ccb5bd72fe636b1a82af98b8e4e20c4`
