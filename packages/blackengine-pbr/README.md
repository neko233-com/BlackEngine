# BlackEngine-PBR

Official BlackEngine PBR shading math and material library (pure Wang, no GPU/FFI).

## Features

- Cook-Torrance BRDF: GGX NDF, Smith geometry, Schlick Fresnel
- Metallic/dielectric workflow via `MaterialF0` and `DielectricF0`
- Lighting/shading: `DirectLight`, `Shade` (multiple directional lights + hemisphere ambient + emissive)
- Tone mapping: ACES, Reinhard, exposure, linear/sRGB conversion, RGB8 packing
- Material config: JSON load with strict validation (`LoadConfig`) and `LastError` codes
- Default resources: `src/resources/manifest.json`, `src/resources/default-materials.json`
- Fixture: `tests/resources/sample-materials.json` (separate from default resources)
- Tests: Source/WBC/native (three original files, five cases total)

## API (PascalCase)

`New`, `MakeMaterial`, `AddMaterial`, `FindMaterial`, `HasMaterial`,
`CookTorrance`, `DirectLight`, `Shade`, `MaterialF0`, `DielectricF0`,
`FresnelSchlick`, `DistributionGGX`, `GeometrySchlickGGX`, `GeometrySmith`,
`ApplyExposure`, `TonemapAces`, `TonemapReinhard`, `TonemapToRgb8`, `ToSrgb8`,
`SrgbToLinearChannel`, `LinearToSrgbChannel`, `LoadConfig`, vector/RGB helpers.

## Material JSON

Colours are 0..255 sRGB bytes; metallic/roughness and related factors use integer per-mille fields (`metallicPermille`, `roughnessPermille` 40..1000, `reflectancePermille`, `alphaPermille`, `normalStrengthPermille`, `emissiveStrengthPermille`).

## Verify

```bash
wang test --strict -j1 tests/PBR.test.wang
wang test --strict --native -j1 tests/PBR.test.wang
wang test --strict -j1 tests/Resources.test.wang
wang test --strict --native -j1 tests/Resources.test.wang
wang test --strict -j1 tests/Fixture.test.wang
wang test --strict --native -j1 tests/Fixture.test.wang
```

## Dependencies

- `WangJson` (`https://github.com/neko233-com/wang-json`, branch `main`, exact v3 lock commit `773cb30ac82968053c8108b3193bffce6f522b84`)

License: MIT

## Current pure CPU source qualification / 当前纯 CPU 源码验收

Official Wang1.0.11 CWANG=0, BlackEngine >=0.5.0. Mac ARM64 actual strict165 functions/4 modules zero diagnostics; original `PBR.test.wang` 3 + `Fixture.test.wang` 1 + `Resources.test.wang` 1 each passed Source/WBC/native (15 total), with the original resource bytes and assertions unchanged. Six official import-refactor previews refused only `E_REFACTOR_GRAPH`; exact protected declaration/qualified alias spans (94 external +186 local) migrated the existing aliases, not shading logic. Actual receipt `0382f964bbf3293127426e1d3dd6c9dc3f50ca46364d9f2d521c3489d9f09167`; official v3 WangJson lock `3155c07b47b5c0640de7a5e69bd1ce36d844145d029ff725d820ff1d7138c5e9`. Independent Linux x64 named `GamePbr` (with the exact WangJson graph) branch-installed strict166/5 and representative synthetic material/BRDF Source marker passed [run52868406412](https://github.com/neko233-com/BlackEngine/actions/runs/52868406412); exact v3 lock `60bde7eaf1b4c1e081590904d2e56296b684b303330dd008c29473b488ae5817`. [pbr-cpu-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/pbr-cpu-v0.1.0) source-only immutable record freezes the same qualified source `ae2ddb377884d691a460d48e2890a1365e3d5a15`, not a separately repeated tagged runtime. No rendering, GPU, display, color-quality, device or separate repository qualification.
