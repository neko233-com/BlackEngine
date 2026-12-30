# BlackEngine-TouchFramework

[English](README.md) | 简体中文

纯 Wang 的确定性多点触控手势框架，面向 BlackEngine 的 iOS / Android / Windows / Web / 微信小游戏 / 抖音小游戏统一输入模型。设计参考 Unity 生态的 EasyTouch、Lean Touch 与 Input System EnhancedTouch，但去掉 MonoBehaviour、射线物理和隐式时钟依赖，输入完全由宿主喂入，便于回放、测试和跨平台一致行为。

## 能力

- **单指手势**：Tap、Double Tap、Long Press、8 方向 Swipe、Drag（Begin / Move / End）。
- **多指手势**：Pinch 缩放（含 scale / scaleDelta）、Rotate 旋转（含累计角度与帧增量）。
- **命中区域**：`HitArea` 优先级、启用/消费开关、`exclusive` 独占区域；独占区域抑制全局手势，并可按区域过滤给摇杆。
- **虚拟摇杆**：固定摇杆与浮动摇杆（以按下点为原点）、死区重映射、半径钳制、角度/向量输出；支持多摇杆按 `area` 隔离。
- **事件模型**：统一轮询 `Drain()` 或实现 `Listener` 接口（`OnGesture` / `OnTouch`），同步、有序、无隐藏分配。
- **确定性**：不读系统时钟、不启线程、不依赖哈希顺序；相同输入流与时间戳产生完全相同的事件序列。
- **零宿主依赖**：纯 Wang 包，VM / native / AOT 均可运行。

## 与竞品能力对照

| 能力 | EasyTouch | Lean Touch | EnhancedTouch | 本框架 |
| --- | --- | --- | --- | --- |
| Tap / Double Tap / Long Press | ✓ | ✓ | 需自写 | ✓ |
| 8 向 Swipe | ✓ | 需扩展 | 需自写 | ✓ |
| Drag 三段事件 | ✓ | ✓ | 需自写 | ✓ |
| Pinch / Rotate | ✓ | ✓ | 需自写 | ✓ |
| 命中区域优先级 / 独占吞事件 | ✓ | 部分 | 无 | ✓ |
| 固定 + 浮动虚拟摇杆 | ✓ | 部分 | 无 | ✓ |
| 确定性离线回放/单测 | ✗ | 部分 | 部分 | ✓ |
| 纯 Wang 跨平台零绑定 | ✗ | ✗ | ✗ | ✓ |

## 使用

`wang.toml` 依赖或直接把 `src/Lib.wang` 纳入工程：

```wang
import "path/to/BlackEngine-TouchFramework/src/Lib.wang" as TouchFramework;

const s = TouchFramework.New(TouchFramework.DefaultConfig());
const moveArea = TouchFramework.Area("move", 0.0, 900.0, 450.0, 1624.0 - 900.0, 0);
TouchFramework.AddArea(s, moveArea);

const stick = TouchFramework.FixedJoystick("moveStick", 180.0, 1250.0, 140.0);
TouchFramework.JoystickSetArea(stick, "move");

// 每帧：宿主喂入原始触点
TouchFramework.Begin(s, id, x, y, pressure, timeMs);
TouchFramework.Move(s, id, x, y, pressure, timeMs);
TouchFramework.End(s, id, x, y, pressure, timeMs);
TouchFramework.Update(s, timeMs);          // 无移动也会触发 Long Press
TouchFramework.JoystickUpdate(stick, s);   // 读取 stick.x / stick.y / stick.magnitude / stick.angle

const events = TouchFramework.Drain(s);      // tap / swipe / pinch / rotate / ...
TouchFramework.EndFrame(s);                // 清理 Ended/Canceled 触点
```

## 事件类型

`touchDown`、`touchUp`、`touchCancel`、`tap`、`doubleTap`、`longPress`、`swipe`、`dragBegin`、`drag`、`dragEnd`、`pinchBegin`、`pinch`、`pinchEnd`、`rotate`。

手势事件包含 `id`、坐标、起点、位移、距离、速度、角度、方向、`area`、时间戳；Pinch/Rotate 额外携带 `scale`、`scaleDelta`、`rotation`、`rotationDelta`。

## 测试

```bash
wang test tests/TouchFramework.test.wang
wang test --native tests/TouchFramework.test.wang
```

当前 8 组测试覆盖 Tap/Double Tap、Long Press、8 向 Swipe、Drag、Pinch/Rotate、命中区域优先级/独占、固定/浮动摇杆、取消与重置，历史 VM 与 native 均 8/8 通过；当前独立合成验收：官方 Wang 1.0.11 Linux x64（限定 experimental），CWANG=0。源码提交 `0531708d406f8cc05a6fc1bc2098371fce5cb783`，tree `9e21ca9f80217bde3049508612bdfe7d70b61231`；[run 52766028379](https://github.com/neko233-com/BlackEngine/actions/runs/52766028379)，证据归档 16,979 字节，SHA256 `7506539fc63070ff3af65e47f9c1f32e9d9ccf2b0efd36549cb1b4a0df104d36`。 严格所有权 0 诊断，Source/WBC/native 各 8/8，无失败/不支持；不声明真实设备或其他平台。

## 目录

- `src/Lib.wang`：核心实现。
- `tests/TouchFramework.test.wang`：行为测试。
- `wang.toml`：Wang 包描述。

## 许可

MIT
