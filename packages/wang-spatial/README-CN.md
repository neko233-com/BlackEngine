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

## 已验收源码范围

官方 Wang **1.0.11**、BlackEngine **>=0.5.0**。原有 2 个用例在 Linux x64 的 Source/WBC/native 各自通过，严格所有权零诊断（[run52816818232](https://github.com/neko233-com/BlackEngine/actions/runs/52816818232)）；同批 AssetAudit 单独未通过的容量用例不属于本包范围。[组件源码 v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/wang-spatial-v0.1.0) 与[共享选择器](https://github.com/neko233-com/BlackEngine/tree/mono-core-foundations-v0.1.0) 指向同一不可变提交 `767180a3fd7913971ea2f0331b372b1bc50dcf38`，独立聚合安装严格46/4及 API 标记实际通过（[run52819066075](https://github.com/neko233-com/BlackEngine/actions/runs/52819066075)）。多个成员一起安装时使用共享选择器。不声称重复执行了各组件 tag 的运行测试，也不代表 Full 或物理设备验收。
