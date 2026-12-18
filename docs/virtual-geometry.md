# VirtualGeometry（官方可选模块）

参考三js-nanites 的 cluster 层级与屏幕误差 LOD 思路，**不是 UE5 Nanite**。纯 Wang、int64 Q16 定点、确定性、无全局可变。

## 接口

`ClusterAdd / TriAdd / Select / SelectHierarchy / SelectFrustum / Render / MeshNew / CameraNew / CameraSetFrustum / QOne`，公开 API PascalCase。

- `Select`：保留的扁平阈值选择（向后兼容）。
- `SelectHierarchy`：cluster 层级切分——根簇 `error <= error_limit` 直接选中；误差更大的父簇细化到子簇；可见的无子叶簇必选；父簇被前向平面剔除时跳过整棵子树；结果按 id 稳定排序，循环层级与负阈值返回 `ok=false`。
- `SelectFrustum`：在层级切分上增加 Q16 定点视锥锥体剔除（方向归一化 + 对角 tan 保守包围盒 + 宽高比），`CameraSetFrustum` 设置 `tan_half_q16` 与 `aspect_q16`；宽高比越大横向保留越多，反向相机全剔除，非正参数拒绝。

## 已验证（2026-12-18 更新）

- 扁平 golden：三簇注册 → error_limit=500 选中 1 簇；5000 选中 3 簇且 id 升序稳定；双跑 hash 一致。
- 层级 golden：root(1000) → child(100,500) → grandchild(10) 与独立 root(0)：limit 1000 选 `[10,40]` 5 tris；500 选 `[20,21,40]` 7 tris；50 选 `[21,30,40]` 6 tris；反向相机整树剔除为 0；循环层级与负阈值拒绝；`Render` 非黑且 `frame_hash != 0`。
- 视锥：aspect=1、tan=0.5 时侧向 20 单位的簇被剔除，aspect=4 时保留；反向相机为 0；方向向量 (3,0,0) 归一化后正常；非正 tan/aspect 拒绝。
- 双端：`wang test tests/virtual_geometry.test.wang -j 1` 与 `--native` 均 4/4。

## 边界

- `[blocked]` 真 GPU virtual geometry / cluster shader / streaming IO。
- `[planned]` 遮挡剔除、屏幕投影/真实视锥、多材质、真场景与相机接线；当前 Q16 前向平面仅保守可见性。
- 网络中断导致原参考仓库未实际读取，借鉴点来自公开思路；未读取到仓库内容时如实标注。
