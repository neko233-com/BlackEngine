# BlackEngine-PBR

BlackEngine 官方通用 PBR 渲染数学与材质库（纯 Wang，无 GPU/FFI 依赖）。
Official engine-level PBR shading math & material library for BlackEngine (pure Wang, no GPU/FFI).

## 功能 / Features

- Cook-Torrance BRDF：GGX NDF、Smith 几何项、Schlick Fresnel
- 金属/电介质工作流：`MaterialF0`、`DielectricF0`
- 光源与着色：`DirectLight`、`Shade`（多方向光 + 半球环境光 + 自发光）
- 色调映射：ACES、Reinhard、曝光、sRGB/线性互转、RGB8 打包
- 材质配置：JSON 加载与严格校验（`LoadConfig`），带错误码 `LastError`
- 默认资源：`src/resources/manifest.json`、`src/resources/default-materials.json`
- 测试夹具：`tests/resources/sample-materials.json`（独立目录，不混用默认资源）
- 单元测试：VM + native 双模式（每文件 5 个用例）

## API（PascalCase）

`New`, `MakeMaterial`, `AddMaterial`, `FindMaterial`, `HasMaterial`,
`CookTorrance`, `DirectLight`, `Shade`, `MaterialF0`, `DielectricF0`,
`FresnelSchlick`, `DistributionGGX`, `GeometrySchlickGGX`, `GeometrySmith`,
`ApplyExposure`, `TonemapAces`, `TonemapReinhard`, `TonemapToRgb8`, `ToSrgb8`,
`SrgbToLinearChannel`, `LinearToSrgbChannel`, `LoadConfig`, `V3*`, `RgbOf`, `RgbAdd/Scale/Mul/Lerp`, `Luminance`.

## 材质 JSON 约定

颜色为 0..255 sRGB 字节；金属度/粗糙度等使用千分比整数（`metallicPermille`、`roughnessPermille` 40..1000、`reflectancePermille`、`alphaPermille`、`normalStrengthPermille`、`emissiveStrengthPermille`），避免浮点 JSON 依赖。

## 验证 / Verify

```bash
wang test tests/PBR.test.wang
wang test --native tests/PBR.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Resources.test.wang
wang test tests/Fixture.test.wang
wang test --native tests/Fixture.test.wang
```

## 依赖 / Dependencies

- `wjson` (`https://github.com/neko233-com/wang-json`, tag `v0.1.0`) — 通用 JSON 二方库复用。

License: MIT
