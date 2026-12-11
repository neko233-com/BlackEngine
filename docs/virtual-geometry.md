# VirtualGeometry（官方可选模块）

参考三js-nanites 的 cluster 层级与屏幕误差 LOD 思路，**不是 UE5 Nanite**。纯 Wang、int64 Q16 定点、确定性、无全局可变。

## 接口

`ClusterAdd / TriAdd / Select / Render / MeshNew / CameraNew / QOne`，公开 API PascalCase。

## 已验证

- golden：三簇注册 → error_limit=500 选中 1 簇；5000 选中 3 簇且 id 升序稳定；双跑 hash 一致。
- 出图：8×8 RGB，选中簇绘制非黑、frame_hash != 0。
- 双端：`wang test tests/virtual_geometry.test.wang -j 1` 与 `--native` 均 2/2。

## 边界

- `[blocked]` 真 GPU virtual geometry / cluster shader / streaming IO。
- `[planned]` 遮挡剔除、多材质、真场景与相机接线。
- 网络中断导致原参考仓库未实际读取，借鉴点来自公开思路；未读取到仓库内容时如实标注。
