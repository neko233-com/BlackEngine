# Prefab 与运行时热更

实现：`src/scene/prefab.wang`。状态口径见 `docs/unity-parity.md`。

## 1. 模型

| 对象 | 内容 |
|---|---|
| `Prefab` | 模板：实体列表，按**稳定 local_id** 索引（从场景 YAML 构建时 = 实体 id），每个实体可选一个图片 asset 路径 |
| `PrefabInstance` | 一份运行时副本：`local_id -> live_id`、每个条目已获取的 asset handle/path、下一个可用 id |
| `PrefabDiff` | `added / modified / removed / assets_swapped` |

## 2. 运行时热更流程

1. 启动时 `prefab_instantiate`：新实体用 fresh id 加入场景。
2. 运行中改模板源（YAML -> `Doc` -> `Prefab`）。
3. `prefab_apply` / `prefab_apply_all` 原地对账每个实例：
   - 模板有、实例没有 -> 新增（fresh id）
   - 两边都有 -> 原地更新 transform / material / visible / name / mesh
   - 实例有、模板没有 -> 从场景删除并释放 asset
4. 全程不重启、不重建实例，已有实体 id 不变。

## 3. Asset 语义

- asset 走引用计数的 `AssetManager`。
- 模板路径**非空且变化**：释放旧 handle，加载新 handle，`assets_swapped += 1`。
- 模板路径**为空**：视为“不管理”，实例保留当前 asset（YAML 编辑不会静默丢掉纹理引用）。
- 实例删除：释放其 asset。

## 4. 确定性

- 模板顺序决定新增顺序；无墙钟、无随机源。
- 同一模板重复 apply 是幂等的（第二次 `modified = 0`）。
- 测试：`tests/prefab.test.wang` 5/5，解释器 + native AOT。

## 5. 已验收 / 未做

| 项 | 状态 | 证据 |
|---|---|---|
| 实例化 fresh id | done | `instantiate_uses_fresh_ids` |
| 修改对账 + 幂等 | done | `apply_modifies_then_is_idempotent` |
| 新增 / 删除对账 | done | `apply_adds_and_removes` |
| 图片资源替换（引用计数） | done | `asset_swap_goes_through_the_manager` |
| YAML 源编辑 -> 活实例热更 | done | `yaml_edit_hot_reloads_live_instances` |
| native AOT | done | `--native` 5/5 |
| 嵌套 Prefab | planned | — |
| 单实例 override（只改某一份副本） | planned | 当前模板全局覆盖 |
| 编辑器 UI 接入 Prefab 面板 | planned | 目前是库 + 测试 |
| YAML 持久化 asset 字段 | planned | asset 目前由 API 设置，YAML 不承载 |

## 6. 边界

- 没有 GameObject 容器：Prefab 只是实体模板 + 实例映射，不引入 Unity 的序列化体系。
- 没有反射：字段同步是显式白名单（transform/material/visible/name/mesh）。
