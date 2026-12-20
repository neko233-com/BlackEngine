# Prefab 与运行时热更

实现：`src/scene/Prefab.wang`。状态口径见 `docs/unity-parity.md`。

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

## 3. 嵌套 Prefab

- `prefab_add_nested(parent, local_id, child, offset)` 把子 Prefab 挂进模板。
- `prefab_instantiate` / `prefab_apply` 内部先 `prefab_flatten`：深度优先展开成单一实体表。
- 键空间：顶层实体键**不变**（= local_id）；嵌套实体键 = `父命名空间 × 1000003 + local_id`。子槽的命名空间 = `父命名空间 × 1000003 + 槽 local_id`（顶层父命名空间为 -1，因此第一层键 = `槽 id × 1000003 + 子实体 id`）。
- 偏移逐层累加到子实体位置。
- 深度 ≤ 3 仍在 int64 内；顶层实体 id 应远小于 1000003，避免与嵌套键碰撞。
- 子 Prefab 被修改/删除时，父模板下一次 `prefab_apply` 会按既有 diff 逻辑增删改活实例。

## 4. 单实例 Override

- `PrefabInstance.overrides`：`(local_id, field)` 唯一；field = `position|rotation|scale|albedo|visible`。
- apply 顺序：模板同步 → 应用 override。override 永远赢过模板。
- 模板实体被删除时，其 override 在下一次 apply 中清理。
- 清除 override 后下一次 apply 回到模板值。

## 5. Asset 语义

- asset 走引用计数的 `AssetManager`。
- 模板路径**非空且变化**：释放旧 handle，加载新 handle，`assets_swapped += 1`。
- 模板路径**为空**：视为“不管理”，实例保留当前 asset（YAML 编辑不会静默丢掉纹理引用）。
- 实例删除：释放其 asset。

## 6. 确定性

- 模板顺序决定新增顺序；无墙钟、无随机源。
- 同一模板重复 apply 是幂等的（第二次 `modified = 0`）。
- 测试：`tests/Prefab.test.wang` 13/13，解释器 + native AOT。

## 7. 已验收 / 未做

| 项 | 状态 | 证据 |
|---|---|---|
| 实例化 fresh id | done | `instantiate_uses_fresh_ids` |
| 修改对账 + 幂等 | done | `apply_modifies_then_is_idempotent` |
| 新增 / 删除对账 | done | `apply_adds_and_removes` |
| 图片资源替换（引用计数） | done | `asset_swap_goes_through_the_manager` |
| YAML 源编辑 -> 活实例热更 | done | `yaml_edit_hot_reloads_live_instances` |
| native AOT | done | `--native` 13/13 |
| 嵌套 Prefab 展开 / 子模板热更 / 删除 | done | `nested_prefab_expands_with_namespaced_keys`、`nested_child_edit_hot_reloads`、`nested_child_removal_despawns` |
| 单实例 override（位置/旋转/缩放/albedo/可见） | done | `override_wins_over_template_then_clears`、`override_is_dropped_with_its_entity` |
| 编辑器 UI 接入 Prefab 面板 | planned | 目前是库 + 测试 |
| YAML 持久化 asset 字段 | done | `yaml_asset_round_trips_escaped_path`（转义往返无损、空值不输出 asset 行、长度越界容错）、`yaml_asset_drives_prefab_instantiate_and_swap`（实例化引用计数、swap 旧 refs=0/新 refs=1、重复 apply 幂等） |

## 8. 边界

- 没有 GameObject 容器：Prefab 只是实体模板 + 实例映射，不引入 Unity 的序列化体系。
- 没有反射：字段同步是显式白名单（transform/material/visible/name/mesh）。
