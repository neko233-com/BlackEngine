# Component 挂载模型

状态口径与 `docs/unity-parity.md` 一致。实现：`src/core/Component.wang` + `src/camera/CameraComponent.wang`。

## 1. 脚本组件 Component

在 BlackEngine 中，Unity 的 MonoBehaviour 对应 Wang 的 `Component` 接口。可在 **组件 → Wang 组件 API** 查看并复制计数器示例。代码结构面板会标识声明了 `implements comp.Component` 的类。

将 [Component.wang](../src/core/Component.wang) 导入为 `comp`，并使用示例中的 `Counter` 类。以下代码创建组件，挂到稳定实体 7，推进一步后停用，最后卸载。

```wang
const registry = comp.RegNew();
const counter = new Counter { id: 7, on: true, ticks: 0 };
comp.RegAttach(registry, counter);
comp.RegTick(registry, 1.0 / 60.0);
AssertEq(counter.ticks, 1);
counter.SetEnabled(false);
comp.RegTick(registry, 1.0 / 60.0);
AssertEq(counter.ticks, 1);
comp.RegDetach(registry, 7, "counter");
```

`@Editor.Inspector` 声明的是编辑器表单。运行时需要的行为由游戏代码显式挂载。

- `Component` 是接口：身份（`Entity` 和 `Kind`）、生命周期（`Enabled`、`SetEnabled`、`Tick`）、数值属性（`PropCount`、`PropName`、`PropF64`、`SetPropF64`）、快照（`ToData`）。
- `ComponentRegistry` 通过 `ComponentList` 保持组件引用，运行期按 `(entity, kind)` 查找。同一对键重复挂载 = 原地替换（Unity 语义），计数进 `replaced`。
- 具体模块实现接口并保留自己的强类型 API：`CameraComponent.cam` 是 `VirtualCamera`。持有具体类引用的系统可以直接用强类型接口；只拿注册表的系统用属性袋。
- 没有 GameObject 容器：实体仍是 `scene.Entity`，组件挂在实体 id 上，互不侵入。

## 2. 热重载安全

- 注册表里没有函数指针、没有闭包、没有模块句柄。
- 组件状态可导出为确定性文本（`RegSnapshot` → `ToData`），模块替换后由所属模块的工厂重建（`CameraComponentRestore`）。
- 实测：快照 → 新注册表 → 恢复 → 再快照，逐字节相同。

## 3. 性能

- `RegTick` 单遍遍历，无分配；每帧只做接口派发与已有对象的字段更新。
- `RegAttach` / `RegDetach` 是稀有操作，允许 O(n) 列表操作。
- 确定性 archetype 签名视图：`RegSignature`（每实体 kinds 排序逗号连接）、`RegSignatures`（全局唯一签名排序）、`RegArchetypeCount/Entities`；不做 SoA 重排，tick 仍按 attach 顺序。

## 4. 编辑器接线

- `EditorState.components` 持有注册表。
- `c` 键对选中实体挂载/卸载 camera 组件。
- 选中与移动时同步组件 follow 目标；`EditorTickComponents` 以固定 `1/60` 步长推进。
- 删除实体时自动卸载其组件。

## 5. 验收

| 项 | 状态 | 证据 |
|---|---|---|
| attach / replace / detach / query / count / kinds / entities | done | `tests/Component.test.wang` 8/8 |
| tick 只跑 enabled，顺序确定 | done | 同上 |
| 快照 → 恢复 → 快照字节一致（热重载） | done | 同上 |
| 双跑逐位一致 | done | 同上 |
| 编辑器挂载/同步/删除/tick 接线 | done | `tests/EditorComponents.test.wang` 4/4 |
| 解释器 + native AOT | done | 两个文件均 `--native` 通过 |
| 强类型 getter/setter | done | `CameraComponent.cam` 字段 + `CameraCompFov/SetFov/Priority/SetPriority/Follow/SetFollow/Pos`，与属性袋索引同步（`tests/Component.test.wang` 8/8 VM+native） |
| archetype 签名查询 | done | `RegSignature/RegSignatures/RegArchetypeCount/RegArchetypeEntities`；SoA 批量迭代优化仍未做 |

## 6. 边界

- 注册表恢复后只有接口视图，拿不回具体类型（无向下转型）；强类型 getter/setter 由持有 `CameraComponent` 的调用方使用，或先 `CameraComponentRestore` 得到具体实例。
- 持有注册表时可通过接口值设置启用状态，例如 `comp.RegGet(registry, 7, "counter").SetEnabled(false)`。
