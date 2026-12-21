# wang-spatial

[English](README.md) | 简体中文

2D 空间几何：AABB、圆与射线-AABB 相交检测。

## API

- `Aabb` 构造、包含、重叠与合并
- `Circle` 包含/相交
- `RayAabb` 返回命中距离与法线

## 测试

```bash
wang test libraries/wang-spatial/tests/*.test.wang
wang test --native libraries/wang-spatial/tests/*.test.wang
```
