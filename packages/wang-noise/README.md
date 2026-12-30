# wang-noise

English | [简体中文](README-CN.md)

Deterministic value noise, FBM and Worley noise.

## APIs

- `Value2D`/`Fbm2D`/`Worley2D` seeded deterministic sampling
- Integer hash based, no global state
- Outputs normalised to 0..1 floats and scaled ints

## Test

```bash
wang check packages/wang-noise --ownership
wang test packages/wang-noise --strict
wang test packages/wang-noise --wbc --strict
wang test packages/wang-noise --native --strict
```
