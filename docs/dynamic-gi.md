# DynamicGI（官方可选模块）

定点 probe 网格 + 四邻域能量扩散；无墙钟/随机/全局可变。

## 接口

`GiNew / GiSetSource / GiBake / GiSample / GiApply`。

## 已验证

- 4×4 网格、1 光源、3 次 bounce：16 probe、lit>1、hash 稳定。
- 同构世界双跑 hash 相等；`GiBake` 连续调用会继续扩散（非幂等，语义如此）。
- `GiApply` 双跑 frame_hash 一致。
- 双端：`wang test tests/dynamic_gi.test.wang -j 1` 与 `--native` 均 2/2。

## 边界

`[planned]` 真辐射度/光照探针体积/GPU 积分；`[blocked]` 真场景烘焙资源。
