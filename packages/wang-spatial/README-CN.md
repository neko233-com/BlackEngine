# wang-spatial

[English](README.md) | 简体中文

2D 空间几何：AABB、圆与射线-AABB 相交检测。

## API

- `Aabb` 构造、包含、重叠与合并
- `Circle` 包含/相交
- `RayAabb` 返回命中距离与法线

## 测试

```bash
wang check packages/wang-spatial --ownership
wang test packages/wang-spatial --strict
wang test packages/wang-spatial --wbc --strict
wang test packages/wang-spatial --native --strict
```
