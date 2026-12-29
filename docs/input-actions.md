# 动作绑定与输入路由

[Actions.wang](../src/input/Actions.wang) 将按键、手柄按钮和模拟轴映射到动作。以下示例以 `input` 导入该模块。

## 迁移共享绑定

原先先建 `MapNew("game")`，再将实例传给 `RouterPush(router, map)` 的代码需要调整。现在先调用 `RouterPush(router, "game")`，路由器创建并持有动作表，返回该表在路由器中的索引。用 `router.maps.Get(mapSlot)` 取得活动实例，再配置绑定。单独使用的动作表仍可通过 `MapNew` 创建。

```wang
const router = input.RouterNew();
const mapSlot = input.RouterPush(router, "game");
const map = router.maps.Get(mapSlot);
const binding = input.BindKey("J");
const slot = input.MapBind(map, "attack", binding);
const changed = input.MapSetBindingScale(map, "attack", slot, 0.75);
```

`MapBind` 复制绑定配置，返回该动作内的绑定索引。注册后修改原始 `binding.scale` 不再影响已注册的绑定。请保存动作表、动作名和绑定索引，调用 `MapSetBindingScale` 更新倍率。下次 `RouterUpdate` 收到按下的 J 时，`RouterValue(router, "attack")` 返回 `0.75`。动作不存在或索引越界时，更新返回 `false` 且不修改动作表。

同一个配置注册到多个动作时，每个动作都有独立的副本。需要联动时，逐个更新对应动作的绑定。普通按键无需调节倍率时可继续用 `MapBindKey`。

可运行示例见 [InputActions.test.wang](../tests/InputActions.test.wang) 中的 `RouterOwnsLiveMapAndBindingSlots` 和 `KeyBindingsAreOwnedPerActionAndEditableBySlot`。
