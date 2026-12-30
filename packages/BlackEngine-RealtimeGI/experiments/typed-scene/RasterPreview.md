# Candidate-only typed Metal GI → shared CPU raster proof

This is a maintainer experiment against the exact frozen private **1.1.0 candidate** compiler, not the released/default stock provider. The normal engine implementation remains the official Wang1.0.11 CPU raster scope in `../../docs/RasterGi.md`. No candidate source `.wang` file is placed in the normal module inventory. `SceneRasterPreview.patch` adds only one synthetic probe, using the existing reviewed `ScenePreview.patch` adapter rather than duplicating the provider or transport. The verifier copies the known exact source closure and materializes only the two required candidate files into a private temporary directory. It explicitly requires `--run-own-metal` on Darwin arm64 and checks the exact compiler SHA before effects. No desktop, visible window, external program in deployed runtime, arbitrary user project/scene, or physical capture.

Actual source authority BlackEngine `a6c047434465c40ce87452f74aeb1a0ad4ec163b`, tree `45b287e2eaa0b9b14dfda50b9a44739fcb875914`; independently verified all 23 product source Git blob IDs against this immutable source. Exact prior frozen candidate compiler `c3af6b906f918b0aa1904a40d21f21dee161a1e3b1116a4d8c0d7452b4e5b5fb`, private e5+ARM+GI59 source and stock GI asset pin in `SceneRasterCandidate.json`. Genuine Apple M4 headless Metal executed two bounded GI dispatches (one per revision), real terminal fence readback and close. Strict zero 738 functions/25 modules. Native BGR bytes match existing Wang CPU and original independent `SceneOracle` exact prior digests. The new independent `SceneRasterOracle.py` imports that oracle and predicts all 192 RGB bytes from the known air probe and integer pixel-center coverage. Both detached admitted BGR fields pass through the **same current existing CPU raster** with exact output and all 64 pixels. This is not GPU rasterization or a rendered full mesh scene.

- Initial revision2: Q8 `(85,537,8)` → RGB `(43,134,1)`; 15 covered pixels, full RGB SHA256 `8eeebd09e33682d84f2ca876cf322feaaa071cff50f13577f3cd061573df3ce9`.
- Moved revision4: Q8 `(32,528,8)` → RGB `(16,132,1)`; 15 covered pixels, full RGB SHA256 `6dc2533993684ec66d7a1d2e1bc7c1155357514942374cc74fd2ae75cab4c680`.

Both use the same 16³ normalized scene, 4096 cells, exact center point, two bounces, five steps, bound389120. The protected Metal provider predates the later negative-endpoint DDA correction; this exact fixture does not establish parity for that boundary, general geometry, other lights, clipmaps, physical display, GPU raster, renderer throughput, or production Lumen. The two RGB images are synthetic own-target bytes only. No CPU substitute was used for the actual Metal result.

Run with the exact protected compiler available to a maintainer, optionally verifying `SceneRasterOracle.py` first:

```sh
python3 VerifySceneRasterCandidate.py --source-root <exact-engine-source-root> --compiler <exact-private-candidate> --receipt <new-owned-file> --run-own-metal
```

See `RasterQualificationReceipt.json` for exact portable raw hashes and actual stdout. The private build log hash is retained separately (machine path omitted from this public record).
