# wang-spatial

English | [简体中文](README-CN.md)

2D spatial primitives: AABB, circles and ray-AABB intersection.

## APIs

- `Aabb` constructors, containment, overlap and merge
- `Circle` containment/intersection helpers
- `RayAabb` hits with entry distance and normal

## Test

```bash
wang check packages/wang-spatial --ownership
wang test packages/wang-spatial --strict
wang test packages/wang-spatial --wbc --strict
wang test packages/wang-spatial --native --strict
```
