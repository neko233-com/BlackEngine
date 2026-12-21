# wang-spatial

English | [简体中文](README-CN.md)

2D spatial primitives: AABB, circles and ray-AABB intersection.

## APIs

- `Aabb` constructors, containment, overlap and merge
- `Circle` containment/intersection helpers
- `RayAabb` hits with entry distance and normal

## Test

```bash
wang test libraries/wang-spatial/tests/*.test.wang
wang test --native libraries/wang-spatial/tests/*.test.wang
```
