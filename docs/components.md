# Component 挂载模型

状态口径与 `docs/unity-parity.md` 一致。实现：`src/core/Component.wang` + `src/camera/CameraComponent.wang`。

## 1. 设计

Wang 有 `interface` + 动态派发，但**没有类向下转型**，也没有用户泛型。所以：

- `Component` 是接口：身份（`entity`/`kind`）、生命周期（`enabled`/`tick`）、数值属性袋（`prop_*`）、可移植快照（`to_data`）。
- `ComponentRegistry` 只存 `List<Component>`，运行期按 `(entity, kind)` 查找。同一对键重复挂载 = 原地替换（Unity 语义），计数进 `replaced`。
- 具体模块实现接口并保留自己的强类型 API：`CameraComponent.cam` 是 `VirtualCamera`。持有具体类引用的系统可以直接用强类型接口；只拿注册表的系统用属性袋。
- 没有 GameObject 容器：实体仍是 `scene.Entity`，组件挂在实体 id 上，互不侵入。

## 2. 热重载安全

- 注册表里没有函数指针、没有闭包、没有模块句柄。
- 组件状态可导出为确定性文本（`reg_snapshot` → `to_data`），模块替换后由所属模块的工厂重建（`camera_component_restore`）。
- 实测：快照 → 新注册表 → 恢复 → 再快照，逐字节相同。

## 3. 性能

- `reg_tick` 单遍遍历，无分配；每帧只做接口派发与已有对象的字段更新。
- `reg_attach` / `reg_detach` 是稀有操作，允许 O(n) 列表操作。
- 确定性 archetype 签名视图：`RegSignature`（每实体 kinds 排序逗号连接）、`RegSignatures`（全局唯一签名排序）、`RegArchetypeCount/Entities`；不做 SoA 重排，tick 仍按 attach 顺序。

## 4. 编辑器接线

- `EditorState.components` 持有注册表。
- `c` 键对选中实体挂载/卸载 camera 组件。
- 选中与移动时同步组件 follow 目标；`editor_render` 以固定 `1/60` 步长 tick（确定性，不读墙钟）。
- 删除实体时自动卸载其组件。

## 5. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| attach / replace / detach / query / count / kinds / entities | done | `tests/Component.test.wang` 7/7 |
| tick 只跑 enabled，顺序确定 | done | 同上 |
| 快照 → 恢复 → 快照字节一致（热重载） | done | 同上 |
| 双跑逐位一致 | done | 同上 |
| 编辑器挂载/同步/删除/tick 接线 | done | `tests/EditorComponents.test.wang` 3/3 |
| 解释器 + native AOT | done | 两个文件均 `--native` 通过 |
| 强类型 getter/setter | done | `CameraComponent.cam` 字段 + `CameraCompFov/SetFov/Priority/SetPriority/Follow/SetFollow/Pos`，与属性袋索引同步（`tests/Component.test.wang` 7/7 VM+native） |
| archetype 签名查询 | done | `RegSignature/RegSignatures/RegArchetypeCount/RegArchetypeEntities`；SoA 批量迭代优化仍未做 |

## 6. 边界

- 注册表恢复后只有接口视图，拿不回具体类型（无向下转型）；强类型 getter/setter 由持有 `CameraComponent` 的调用方使用，或先 `CameraComponentRestore` 得到具体实例。
- 接口方法默认私有于具体类，外部通过接口值调用（测试里 `reg_get(...).set_enabled(...)`）。
