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

## 轴输入与动作边沿

`MapSetAxis` 和 `MapSetMouse` 将非有限样本转换为零。之前活跃的轴动作在下一次更新时正常释放，其他按键及轴继续参与。`MapBind` 遇到非有限倍率返回 `-1`，`MapSetBindingScale` 返回 `false`，`MapSetDeadZone` 保留原死区。失败的配置操作不会创建新动作。

包含 X 或 Y 绑定的动作按过滤后的向量生成按下、持续和释放事件。有限大向量在归一化时避开平方溢出，合计溢出的通道归零。按键匹配直接检查令牌是否存在，调用方列表保持原样。

M4 的 VM、native 和独立 AOT 各通过 15 项契约。ChronoArena 混合设备的 480 tick 回放在三个入口的终态均为 `28441775`，轨迹为 `1367817846`，实体设备待验。

同一原生微基准交替测四对，每次更新 160,000 个输入帧，动作摘要均为 `1200000`。基线 164–221 ms，候选 163–200 ms，两组中位数分别为 186 和 175.5 ms。测量范围只包含动作表与输入样本。

Win32 轮询在每次开始时清零上次滚轮轴的增量，持续型手柄轴保持原样。[无消息轮询](../tests/WindowWheelFrame.test.wang) 确认滚轮动作只释放一次，VM/native 各通过 1 项。该测试未加载 Windows FFI。含平台层的严格检查前后均有 33 条既有诊断，实际 Windows 窗口与设备待验。
