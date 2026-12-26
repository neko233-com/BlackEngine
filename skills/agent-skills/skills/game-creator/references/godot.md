# Godot 实现与验收

## 定位工程

- 找到 `project.godot`，检查 `config/features`、主场景、输入映射、Autoload、物理频率与渲染方法。结合 CI、现有脚本和 `godot --version` 确定版本。不要把项目文件格式号当作引擎版本。
- 查 `addons/`、`.gdextension`、`.csproj` 和导出预设。C# 项目核对 .NET 版编辑器、SDK、已有构建方式及目标平台支持。以下示例面向 Godot 4，3.x 先查对应版本 API 和命令行选项。
- 用匹配的编辑器可执行文件替代下文 `godot`，Windows 可用带控制台的版本。运行 `godot --help` 确认参数，部分版本会静默忽略未知参数。见 [Godot 命令行说明](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html)。

## 按空间模式落地

按 [空间约定](dimensions.md) 选一条主路径。以下使用 Godot 4 命名。

- **2D**　用 `CharacterBody2D` 驱动角色、`Area2D` 表示航标范围、`Camera2D` 跟随。俯视场景让脚底参与 Y 排序。用当前世界画布的逆变换换算触点，检查 HUD 所在的 `CanvasLayer` 与世界层分离。
- **2.5D**　用 `Node3D` 搭景、`CharacterBody3D` 沿合法平面或轨道移动、`Camera3D` 固定观察角。正交时结合 `size` 和 `keep_aspect` 验证横竖屏。每次滑动解算后核对受限轴，前景遮挡与实际阻挡分层。
- **3D**　第三人称可用 `SpringArm3D` 管理机位距离，排除自身碰撞并测窄巷回位。用 [Camera3D](https://docs.godotengine.org/en/stable/classes/class_camera3d.html) 的 `project_ray_origin` 与 `project_ray_normal` 从实际视口位置取射线，在 `_physics_process` 中执行[空间查询](https://docs.godotengine.org/en/stable/tutorials/physics/ray-casting.html)。若航标是 `Area3D`，查询需包含区域及对应掩码。

## 纵向打通一次点灯

1. 把可复用航标做成场景，根节点持有稳定 `beacon_id`，子节点分管可见物、交互区、声光。关卡实例只覆盖位置和配置。若重复编辑同一 `.tscn`，指定一人合并。
2. 用 `Resource` 描述油耗等只读配置。会随一局变化的灯油和已亮列表归会话持有，避免修改共享资源导致多个实例同步点亮。跨场景确需共享时再接现有 Autoload。
3. 通过 Input Map 将键盘、手柄和触控按钮映射到同一意图。让 UI 先消费操作，世界交互可用 `_unhandled_input`，移动和碰撞在 `_physics_process` 推进。一次按下不在两处结算。
4. 交互区负责判定候选航标，规则层消费 `light_beacon`。仅成功后发出 `beacon_lit`，表现层订阅更新灯光、音效与 HUD。离场时断开长生命周期发布者上的临时订阅。
5. 将进度存到项目的 `user://` 存档槽，以 ID 恢复场景。在接收输入前恢复已亮状态，读档只重建画面，避免重发奖励。菜单暂停时检查节点的处理模式和焦点返回。

## 运行和测试

在工程根目录，确认主场景存在且允许本地导入后，按当前版本支持的参数分步执行。为每步设外部超时，失败时先保留日志。

```sh
godot --headless --path . --import
godot --headless --path . --quit-after 120
```

第一步检查导入错误，第二步只验证启动若干次迭代。记录脚本和资源错误，退出码为零也要检查日志。已有测试插件则沿用插件入口。没有时可在项目测试目录建最小 `SceneTree` 驱动，例如下列结构中的 `BeaconCase` 要换成项目实际夹具。

```gdscript
extends SceneTree

func _init():
    var result = BeaconCase.replay_duplicate_input()
    var ok = result.oil == 1 and result.lit == ["a"] and result.event_count == 1
    print("duplicate input ok=", ok)
    quit(0 if ok else 1)
```

保存到对应脚本后运行 `godot --headless --path . --script res://tests/beacon_smoke.gd`。初态和操作见[共用夹具](engineering.md)。涉及节点入树、信号或物理时等待对应生命周期与有限帧数，再判定超时。

## 故障回查与交付

| 现象 | 优先检查 |
|---|---|
| 编辑器能跑，导出找不到资源 | 文件名大小写、动态拼接路径、非资源文件导出过滤、预设与模板版本 |
| 交互时有时无 | 碰撞层和掩码、检测开关、Control 事件拦截、当前焦点、暂停状态 |
| 切关后扣两次油 | 同一按键被轮询和回调同时消费、场景重复实例、信号重复连接 |
| 点灯卡顿 | 分开测首次资源加载、着色器准备、叠加灯光与粒子覆盖范围 |

最后在目标渲染环境实际走通启动、选路、点灯、空油回泊与续玩。若任务含导出，确认预设、模板和输出目录，运行对应导出并启动产物。区分无头测试结果和已验证的画面、触控及音频。
