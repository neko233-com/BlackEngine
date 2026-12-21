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
- Tests: VM + native for every test file (5 cases total)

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
wang test tests/PBR.test.wang
wang test --native tests/PBR.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## Dependencies

- `wjson` (`https://github.com/neko233-com/wang-json`, tag `v0.1.0`)

License: MIT
