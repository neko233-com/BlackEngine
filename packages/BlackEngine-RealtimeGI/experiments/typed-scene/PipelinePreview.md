# Candidate-only typed Metal GI → existing whole CPU Scene Pipeline

This maintainer experiment uses the exact frozen private Wang **1.1.0 candidate**, not an official released/default stock provider. The normal engine source uses official Wang1.0.11. No candidate `.wang` is installed in the normal engine module inventory. The probe reuses existing `ScenePreview.patch` typed GI adapter and current Pipeline, without duplicating the provider, transport or renderer. The verifier admits only the exact two new-file patch hunks into a fresh scratch, with the exact reviewed parser, source and candidate compiler hashes, explicit `--run-own-metal` on Darwin arm64, empty PATH, CWANG=0, no plugins, and bounded process lifetime. There is no desktop, visible window, user project or actual physical capture.

Actual engine authority `249d1b1c03a97d05c9dee136e664e17eb1e51df6`, tree `86563672ee489e0a7c2b46ca479c651a74e8df82`; all 25 product source Git blob IDs independently verified. Private compiler SHA256 `c3af6b906f918b0aa1904a40d21f21dee161a1e3b1116a4d8c0d7452b4e5b5fb`, prior frozen e5+ARM+GI59 source and asset authority in the candidate manifest. Actual strict zero, 805 functions/27 modules. Two genuine headless Apple M4 Metal GI submissions, real completed fences/readback, and typed close passed. Complete BGI16512 and BGR49224 match the independent Python oracle and same Wang CPU reference. Both detached fields use the exact same current opt-in CPU Pipeline scene/mesh/camera/depth/clip path. Complete RGB3072 bytes, including uncovered pixels, match the independent 32×32 synthetic pixel oracle.

- Initial revision2 red sky: air irradiance Q8 213, RGB107 red on 16 covered pixels; SHA256 `d3487534b68749d0f68f02552abfa59f3066b291e2b6d14f743aaf6a1be0f86e`.
- Revision3 changed blue sky: Q8 427, RGB53 blue on the same 16 covered pixels; SHA256 `2810b54c757ba0b934798a08a8708feae972038f223dd7b365beef3075f922e4`.

This synthetic own scene has two certified unit cubes, 16³ normalized occupancy, 16 solid cells, one bounce, 16 steps, work limit393216, no active point/sun. The private Metal provider predates the negative-endpoint DDA correction; the exact axis-only/no-point fixture does not establish general shader/CPU parity. No GPU raster, physical display, target-platform breadth, realtime throughput or complete Lumen equivalence is asserted. There is no CPU fallback masquerading as the actual Metal result.

For a maintainer with this exact protected candidate:

```sh
python3 VerifyScenePipelineCandidate.py --source-root <exact-source-root> --compiler <exact-private-candidate> --receipt <new-owned-file> --run-own-metal
```

`PipelineQualificationReceipt.json` contains exact public-safe actual stdout and hashes; the private build path is omitted, leaving the exact raw receipt and build stdout hash for custody.
