# spatial-index — 物理 broadphase 空间索引

纯 Wang（`packages/BlackEngine-SpatialIndex/src/SpatialIndex.wang`），无 webview、无外部依赖。
公开 API 全部 PascalCase；通过 `import "../packages/BlackEngine-SpatialIndex/src/SpatialIndex.wang" as SpatialModel;` 使用。

## 定点与确定性硬约束

- 坐标全部是 `int64` **Q16.16 定点**（`1.0 == 65536`，`SpatialModel.SpQOne()`）。
  **没有 float64 输入**：`Aabb2Q / Aabb3Q` 的六个参数都是定点原值。float64 不参与任何
  碰撞判定或索引决策。
- 无顶层 `var`、无墙钟、无随机源、无全局单例。世界/索引/结果全部显式传参。
- 候选对表示为单个 `int64` key：`lo * stride + hi`，`stride = limit + 1`，`lo < hi`。
  key 同时是身份和排序键：输出按 `(注册 id, 配对 id)` 升序稳定排序，天然去重。
  SAP 轴排序平局用 id（`(axis-min, id)`），四叉/八叉子节点落位也由 id 无关的几何决定；
  全程不依赖 Map/哈希遍历顺序。
- 查询、动态 AABB 重插、节点分裂/合并的结果只由输入状态 + tick 决定。同一初始状态
  与同一 tick 序列，解释器 / native AOT 得到同一 `frame_hash`（见下方数字证据）。

## 推荐策略

| 模式 | 常量 | 推荐场景 | 理由 |
|---|---|---|---|
| **SAP（默认）** | `SpModeSapCode()` | 动态物体为主、每帧大量 AABB 移动 | 轴排序扫描，插入/移除/更新 O(n) 与候选对局部性；动态 AABB 走显式「移除+重插」，`reinserts` 可观测 |
| 四叉树 | `SpModeTree2DCode()` | 静态/准静态大世界，2D | 按空间剪枝，适合分布均匀、少移动的物体 |
| 八叉树 | `SpModeTree3DCode()` | 静态/准静态大世界，3D | 同上，三维扩展 |
| BVH | `SpModeBvhCode()`（旧别名 `SpModeBvhPlannedCode()`） | 混合动静场景、物体数中等；需要树状剪枝又不想维护四/八叉分裂 | 确定性中位分裂，按需从 active 集重建；节点池与深度有硬上限，耗尽显式报错 |

「静态大世界用树、动态用 SAP」不是信仰：四种后端对同一组 AABB 的候选对集合相同（测试中
逐 key 相等），差别只在复杂度与每帧开销。建议默认 SAP；物体几乎不动且世界很大时切树；
动静混合、想要包围盒剪枝时用 BVH。

## API 概览

```
Aabb2Q(min_x, min_y, max_x, max_y) -> Aabb          // Q16.16 int64
Aabb3Q(min_x, min_y, min_z, max_x, max_y, max_z) -> Aabb
SpQOne() -> int64                                   // 65536

QuadTreeNew(bounds, limit, cap, max_depth, max_nodes) -> SpatialTree
OctreeNew (bounds, limit, cap, max_depth, max_nodes) -> SpatialTree
TreeInsert / TreeRemove / TreeUpdate / TreeQuery / TreeFindPairs / TreeReset
TreeNodeCount / TreeSplits / TreeMerges / TreeComparisons / TreePairCount ...

SapNew(dims, axis, bounds, limit) -> SapIndex
SapInsert / SapRemove / SapUpdate / SapFindPairs / SapQuery / SapReset
SapReinserts / SapComparisons / SapPairCount ...

BvhNew(dims, bounds, limit, leaf_cap, max_depth, max_nodes) -> BvhIndex
BvhInsert / BvhRemove / BvhUpdate / BvhFindPairs / BvhQuery / BvhReset
BvhNodeCount / BvhReinserts / BvhComparisons / BvhPairCount / BvhIsActive ...

BroadphaseNew(mode, dims, bounds, limit, cap, max_depth, max_nodes, sap_axis)
BroadphaseInsert / BroadphaseRemove / BroadphaseUpdate
BroadphaseFindPairs / BroadphaseQuery / BroadphaseReset
BroadphaseStatsGet / BroadphaseStatsString
BroadphaseLastCode / BroadphaseLastError / BroadphaseIsActive

BruteForcePairs(boxes, active, limit, dims, stride, out) -> int64   // O(n^2) 基线

SpFrameHash(data) -> int64                          // int64-only 混合，双端一致
BroadphaseSerialize(bp, out)                        // 固定布局快照
BroadphaseSnapshotHash(bp, scratch) -> int64
BroadphaseRestore(bp, data) -> bool                 // 回滚 / 重建
SpSnapshotLen(limit) -> int64
SpPairLo / SpPairHi / SpAabbOverlap                 // 解码与严格重叠判定
```

`Stats`：`mode, dims, objects, nodes, pairs, queries, reinserts, inserts, removals,
updates, comparisons`。`Reset` 只清长度/标志/计数，保留全部预分配节点与 List：帧内零大分配。

## 显式拒绝（不静默）

`id < 0` 或 `id >= limit` → `SpErrIdRangeCode()`；重复 id → `SpErrDuplicateIdCode()`；
空/反转 AABB（`min >= max`）→ `SpErrEmptyAabbCode()`；越出世界边界 → `SpErrBoundsCode()`；
未注册 id 删除/更新 → `SpErrNotFoundCode()`；节点池耗尽 → `SpErrCapacityCode()`；
未知模式 → `SpErrModeCode()`；快照头/布局不匹配 → `SpErrSnapshotCode()`。

四/八叉树节点池耗尽只放弃本次分裂，数据不丢，查询仍正确。BVH 构建期节点池耗尽则本次
`FindPairs / Query` 返回 false 并带 `SpErrCapacityCode()`，不静默丢弃任何 AABB；`max_depth`
到达后继续分裂的节点退化为叶子（整组对象在叶子内两两测试），不会超深。

边界严格：`max == min` 不算重叠；子节点区间按中点切分，跨 splitting plane 的 AABB
留在父节点作为 straddling item，查询同时检查父节点与所有子节点，不漏对、不重复对。

## 快照 / 回滚 / 网络三态

`BroadphaseSerialize` 输出定长 `int64` 数组：`[magic=1970220081, version=1, mode,
dims, limit, cap, max_depth, max_nodes, axis, count, queries, reinserts, inserts,
removals, updates, comparisons, pair_count, bounds(6), 每 id 的 active + 6 坐标]`。
长度 `SpSnapshotLen(limit) = 23 + limit * 7`，顺序只由 id 决定，无哈希遍历。
`BroadphaseRestore` 清空树 / SAP / BVH 三个后端后按 id 升序重建（BVH 下次查询时确定性
重建）；`frame_hash = SpFrameHash(snapshot)`。快照布局未因 BVH 改动，SAP / 四叉 / 八叉
既有快照格式保持兼容。

- **帧同步（输入重放）**：每 tick 用同一输入序列调用 `BroadphaseUpdate`；候选对按 id 排序，
  无顺序歧义；只存输入，不存索引快照。
- **状态同步（快照 + 插值）**：快照是上述定长数组；收到快照后 `BroadphaseRestore` 重建索引。
  重建后候选对集合与源端一致（树形/SAP 顺序由快照唯一决定），不会因为后端或遍历顺序产生不同结果。
- **单机**：帧同步的特例，同一 replay 逻辑。
- **Editor 无运行预览**：索引是纯数据 + 纯函数，不启动游戏也能对世界 `step` / 回滚 /
  把结果画到 `image.Image`；验收用快照 `frame_hash` 与 PNG，不需要运行预览。

## 复杂度

| 操作 | SAP | 四叉/八叉 | BVH |
|---|---|---|---|
| 插入 | 稳定插入排序 O(n)（n = 当前对象数） | O(depth)，分裂时 O(cap · 子节点数) | O(1) 记录 active + box，置脏待重建 |
| 移除 | O(n) 定位 + O(1) 移除 | O(depth + cap)，向上合并 O(子节点数 · cap) | O(1) 置 inactive，置脏待重建 |
| 更新 | 移除 + 重插 O(n)，`reinserts` 计数 | 删除 + 插入，必要时分裂/合并 | O(1) 改 box；相同 box 为 no-op，`reinserts` 计数 |
| 全量候选对 | 扫描轴排序 O(n + k) 区间测试 | 每对象一次区域查询 O(n · visited_nodes + k) | 按需重建 O(n log n) + 树遍历区间测试 O(visited_nodes + k) |
| 空间 | O(n) 列表 + 预分配节点池 | O(n) + O(cap · 节点数) | O(n) + 预分配节点池（二叉树 ≤ 2n − 1 节点） |

`k` = 候选对数；`n = 1000` 实测见下。输出归一化用堆排序 O(k log k)，无临时大分配。

## 数字证据（`tests/SpatialIndex.test.wang`，解释器与 native 逐字相同）

```
quad2d: objects=28 pairs=46 query_pairs=42 nodes=13 splits=3 tree_cmp=346 brute_cmp=378
octree3d: objects=26 pairs=16 nodes=9 splits=1 tree_cmp=16 brute_cmp=325
sap2d: objects=30 pairs=60 sap_cmp=163 brute_cmp=435 tie_order=0,1,2,3
bvh2d: objects=30 pairs=60 nodes=27 bvh_cmp=151 brute_cmp=435
bvh3d: objects=26 pairs=16 nodes=19 bvh_cmp=126 brute_cmp=325
cross: pairs=160 tree_hash=1920472719 sap_hash=1920472719 bvh_hash=1920472719 double_run_equal=true
churn tree: hash=974589054 objects=20 nodes=13 pairs=21 reinserts=6 cmp=21
churn sap : hash=974589054 objects=20 nodes=1  pairs=21 reinserts=6 cmp=71
churn bvh: hash=974589054 objects=20 nodes=15 pairs=21 reinserts=6 cmp=85
reset: pairs=279 nodes_before=512 nodes_after=1 hash=1141929992 reused=true
SCALE2D n=1000 pairs=4737 tree_cmp=4737 sap_cmp=49557 bvh_cmp=31527 brute_cmp=499500 nodes=221 bvh_nodes=255 splits=55 hash=1277663521
SCALE3D n=1000 pairs=447  octree_cmp=447            brute_cmp=499500 nodes=329 splits=41 hash=1807632474
snapshot: words=247 frame_hash=424095843 pairs=72 restore_equal=true bad_rejected=true
bvh snapshot: words=247 frame_hash=279151884 pairs=72 restore_equal=true reset_reused=true
replay ticks: 0:839156693:1428526883|1:1255634526:906099296|2:2052602968:906099296|
3:1419828061:906099296|4:1287153120:906099296|5:798817010:78840448|
6:1523583334:906099296|7:173068129:906099296| double_run_equal=true
```

BVH 对 1000 对象 2D 场景的区间测试次数（`bvh_cmp=31527`）低于暴力基线（`brute_cmp=499500`）
的一半；小用例同样满足 `< brute/2`。候选对集合与 SAP / 四叉 / 八叉 / 暴力逐 key 相等，
双跑（同 AABB 集重建）`pair_hash` 一致。

解释器：`15 passed, 0 skipped, 0 failed`；native AOT：`15 passed, 0 failed, 0 unsupported`。
全量套件未跑（按车道要求只跑单文件）。

## 未做 / [planned]

- **[planned] 多线程 broadphase**：当前单线程；确定性优先。
- **[planned] 连续碰撞检测 / 接触流形 / 求解器**：本模块只产出候选对，不解算。
- 未做空间哈希网格；未做树节点的增量重分期（rebalancing）：四/八叉只做分裂与相邻合并，
  BVH 改动后整树按需重建，不做局部旋转 / 上浮调整。
- 快照不含 `last_error` 字符串（诊断文本不属于权威状态）；不含节点结构，回滚靠确定性重建。
- `SpFrameHash` 是确定性校验和，不是密码学哈希。