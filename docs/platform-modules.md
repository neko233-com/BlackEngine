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

模块元数据在 `platforms/<id>/module.json`，包含 `runtime`、`callbacks`、`aliases` 与 `skill`。导出对应平台时自动激活对应模块及其技能；iOS 模拟器验收使用 `.app`，不是 `.ipa`。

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