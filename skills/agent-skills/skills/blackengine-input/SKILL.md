---
name: blackengine-input
description: BlackEngine 输入系统：动作映射与路由（src/input/Actions.wang）、键鼠与手柄（gamepad.settings.json 改键、18 输入位）、触摸/手势框架（touch-framework：Tap/Swipe/Drag/Pinch/Rotate/摇杆/命中区域）、输入缓冲与回放（InputLog、native-input）。用于输入绑定、改键、触控适配、输入确定性验证。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 输入

**Related skills:** `blackengine-gameplay-frame`、`device-adaptation`、`blackengine-testing`。

输入按三层分开：**宿主采样**（键盘/指针/触摸/手柄）→ **动作路由**（绑定、上下文栈、缓冲）→ **玩法消费**（固定 tick 的输入位或动作值）。模拟层只看到 tick 与确定性输入，不直接读设备。

## 1. 动作绑定与路由（`src/input/Actions.wang`）

```wang
const router = input.RouterNew();
const mapSlot = input.RouterPush(router, "game");
const map = router.maps.Get(mapSlot);
const binding = input.BindKey("J");
const slot = input.MapBind(map, "attack", binding);
const changed = input.MapSetBindingScale(map, "attack", slot, 0.75);
```

- `RouterPush(router, "游戏")` 创建并持有动作表，返回槽位；用 `router.maps.Get(mapSlot)` 取活动实例。旧的先 `MapNew` 再 `RouterPush(router, map)` 写法需迁移。
- `MapBind` 复制绑定，返回动作内绑定索引；修改已注册绑定用 `MapSetBindingScale(map, action, slot, scale)`；动作不存在或索引越界返回 `false` 且不改表。
- 上下文栈（如 game / menu / dialog）按优先级消费输入；支持输入缓冲、消费（consume）与轴辅助。被禁用/被上层消费的输入不得继续影响下层。
- 事件日志/重放：保留按下沿、持续、释放的顺序，不依赖帧率。

## 2. 键盘、手柄与触摸

| 输入源 | 约定 | 文档 |
| --- | --- | --- |
| 键盘 | 动作绑定 + 改键；默认 18 槽位映射与游戏输入位（见 `blackengine-gameplay-frame`） | `docs/player-keyboard.md`、`docs/player-gamepads.md` |
| 手柄 | `gamepad.settings.json`（`be.gamepad/1`）按物理输入位重映射；0 解绑；仅接受 0–127 整数；修改需重启预览并重建 | `docs/player-gamepads.md`、`tools/test-gamepad-map.ps1` |
| 触摸 / 手势 | `packages/touch-framework`：宿主把原始触点转成 `Begin/Move/End/Cancel(id, x, y, pressure, timeMs)`；左上原点、+x 右、+y 下 | `packages/touch-framework/README.md`、`docs/platform-modules.md` |
| 虚拟摇杆 | 固定/浮动摇杆；`HitArea` 按优先级命中，`exclusive` 独占区域抑制全局手势；多摇杆按 `area` 隔离 | `packages/touch-framework/README.md` |
| 输入回放 / 截图验收 | `be preview input STEPS.tsv`、`be cui input STEPS.tsv`、`cui verify-input` | `docs/native-input.md`、`docs/world-input.md` |

- 手柄轴按有符号方向分别判定死区（如 0.35 激活、0.25 释放）；失焦清空手柄状态与待处理短按，掉线只移除该设备来源。
- 手柄/触控不对同一游戏拆玩家；宿主不重复实现手势状态机（`packages/touch-framework` 是唯一实现）。

## 3. 确定性输入与回放

- 模拟层用固定 tick 的输入帧（位掩码或动作快照）；不读 `now_ms()`，不在 `Step` 里查询设备。
- 短按只在按下沿生效一次；多步补帧时短按只给第一步；零步渲染不消费短按。
- 回放记录：`tests` 中的输入脚本/输入日志；重放结果用状态哈希核对，不靠肉眼。
- 输入证据测试：`tools/test-input-evidence.ps1`、`tools/test-input-report.mjs`、`tools/test-keyboard-map.ps1`、`tools/test-gamepad-map.ps1`。

## 4. 验证

```powershell
pwsh -NoProfile -File tools/test-gamepad-map.ps1
pwsh -NoProfile -File tools/test-keyboard-map.ps1
pwsh -NoProfile -File tools/test-input-evidence.ps1
wang test tests/InputActions.test.wang -j 2
wang test tests/InputActions.test.wang -j 2 --native
wang test tests/TouchFrameworkPackage.test.wang -j 2
```

- 合成输入（合成手柄/触控事件）的通过不能替代实体手柄/真机结论；报告里分别写。
- 改输入位、死区、默认绑定时同步更新 `docs/player-gamepads.md` 与相关 map 测试。

## 5. 常见错误

| 现象 | 原因 |
| --- | --- |
| 同时按两个键只有最后一个生效 | 绑定共享了同一可变配置；`MapBind` 会复制绑定，缩放用 `MapSetBindingScale` |
| 菜单关闭后角色立刻释放技能 | 上层上下文消费未隔离；恢复时清空缓冲/按下沿 |
| 手柄改键后不生效 | 修改 `gamepad.settings.json` 后未重新构建/重启预览 |
| 触摸在 UI 上误触发摇杆 | `HitArea` 优先级/`exclusive` 未配置正确 |
| 回放结果与实时不一致 | 模拟读了墙钟/随机或输入未在 tick 边界采样 |
