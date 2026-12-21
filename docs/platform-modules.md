# 平台模块与生命周期

BlackEngine 所有平台统一使用 **hybrid AOT + wanglib 解释**：宿主/引擎关键路径为 AOT（或 `wang-embed`），项目玩法编译为 `gameplay.wanglib` 在运行时解释加载。平台模块只描述宿主能力与默认技能，不生成 C++ 源码。

## 内置模块

| 模块 ID | 别名/平台 | 默认技能 | 运行时 |
| --- | --- | --- | --- |
| `wechat-minigame` | `wechat`、`wechatMiniGame` | `platforms/wechat-minigame/SKILL.md` | `hybrid-aot+wanglib` |
| `douyin-minigame` | `douyin`、`douyinMiniGame`、`toutiao` | `platforms/douyin-minigame/SKILL.md` | `hybrid-aot+wanglib` |
| `ios` | `ios`、`iphone` | `platforms/ios/SKILL.md` | `hybrid-aot+wanglib` |
| `android` | `android`、`apk` | `platforms/android/SKILL.md` | `hybrid-aot+wanglib` |
| `windows` | `windows`、`win32`、`d3d12`、`dx12` | `platforms/windows/SKILL.md` | `hybrid-aot+wanglib` |
| `web` | `web`、`webgpu`、`webgl2`、`browser` | `platforms/web/SKILL.md` | `hybrid-aot+wanglib` |
| `linux` | `linux`、`x11`、`wayland`、`vulkan` | `platforms/linux/SKILL.md` | `hybrid-aot+wanglib` |
| `macos` | `macos`、`mac`、`darwin`、`metal` | `platforms/macos/SKILL.md` | `hybrid-aot+wanglib` |

模块元数据在 `platforms/<id>/module.json`，包含 `runtime`、`callbacks`、`aliases`、`capabilities` 与 `skill`。导出对应平台时自动激活对应模块及其技能；iOS 模拟器验收使用 `.app`，不是 `.ipa`。

## 跨平台触摸/手势模块

所有平台共用引擎包 `packages/touch-framework`（独立仓 `neko233-com/BlackEngine-TouchFramework`，纯 Wang），平台模块技能默认引用，不再在各平台宿主重复实现手势状态机。

- **输入契约**：宿主只把原始触点转成 `Begin/Move/End/Cancel(id, x, y, pressure, timeMs)`；坐标左上原点、+x 向右、+y 向下，时间由调用方传入毫秒，保证 VM / native / 回放结果一致。
- **能力**：Tap、Double Tap、Long Press、8 向 Swipe、Drag、Pinch、Rotate、固定/浮动虚拟摇杆。
- **命中区域**：`HitArea` 按优先级命中，`exclusive` 独占区域抑制全局手势；虚拟摇杆按 `area` 过滤，支持多摇杆隔离。
- **平台映射**：iOS `UITouch`、Android `MotionEvent`、微信/抖音 `onTouch*`、Windows `WM_POINTER`/`WM_TOUCH`、Web Pointer Events、Linux/macOS 宿主指针/触摸事件。
- **模块声明**：8 个平台模块的 `capabilities` 均包含 `touch-framework`；iOS 另声明 `touch`。
- **测试**：`wang test packages/touch-framework/tests/TouchFramework.test.wang` 与 `wang test --native ...` 为 8/8 通过；`tests/TouchFrameworkPackage.test.wang` 验证引擎内集成与平台模块激活兼容。

## 共享基础库（SharedCore）

8 个平台模块统一通过 `packages/shared-core`（独立仓 `neko233-com/BlackEngine-SharedCore`，纯 Wang）共享确定性基础能力：

- `Math`：`Clamp`、`LerpInt`、`Approach`、`WrapInt`
- `Rng`：Park-Miller 确定性随机，支持 `StateOf`/`RestoreRng` 回放恢复
- `Clock`：固定步长累加、`MaxSteps` 死亡螺旋保护、`DroppedMs`、`AlphaPermille`
- `InputMap`：跨触摸/键盘/手柄后端的 `Pressed`/`Held`/`Released` 边沿状态
- `EventBus`：按主题订阅的确定性 FIFO 队列
- `SaveEnvelope`：`BESC1|version|len|sha256|payload` 版本化校验信封

所有 `platforms/*/module.json` 的 `capabilities` 均包含 `shared-core`，技能默认引用；官方 19 个纯 Wang 基础库也统一 vendoring 在 `packages/`，平台宿主不重复实现。集成测试：`tests/SharedLibraries.test.wang`（VM/native 3/3）。

## 项目开关与技能覆盖

`blackengine.project.json`：

```json
{
  "platformModules": { "wechat": true, "douyin": true, "android": true, "ios": true },
  "platformSkillOverrides": { "ios": "platform-skills/ios/SKILL.md" }
}
```

- `platformModules` 支持对象、数组或单个布尔值；显式 `false` 禁用模块，导出时会报错。缺省时导出对应平台默认启用。
- 用户可通过项目级 `platform-skills/<module-id>/SKILL.md` 重写内置技能，或用 `platformSkillOverrides` 指定项目内 `.md` 路径。
- 激活时把技能与 `platform-modules.json` 写入导出包（iOS 为 `Player/platform-skills/<id>/SKILL.md`），`-Materialize` 时同时写入项目 `.opencode/skills/`。

## 生命周期回调

Wang 运行时（`src/platform/PlatformModules.wang`）提供 `Registry` 与 `Lifecycle` 接口：

1. `register` → `OnRegister(id)`
2. `load` → 解析技能（项目覆盖优先于内置）
3. `activate` → `OnActivate(id, skill)`
4. `ready`
5. `Deactivate` → `OnDeactivate(id)` 后再触发 `deactivate` 事件

回调返回非空字符串会中止转换并写入 `LastError`；重复 `Activate` 为幂等操作；模块激活中不允许修改技能覆盖或禁用。

项目还可在 `platform-hooks/<module-id>.ps1` 定义 PowerShell 回调（参数 `-Event -Module -Platform -Skill`），用于导出期观察或扩展生命周期；抛错会中止激活。
