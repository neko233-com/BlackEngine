---
name: blackengine-linux
description: BlackEngine Linux 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Linux 平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：X11/Wayland/Vulkan 宿主承载 AOT 桥，玩法由 `gameplay.wanglib` 解释加载。
- 在 Linux x64 上用 `tools/player.ps1 linux -Project <dir>` 构建。当前支持 X11 或 XWayland 上的 Vulkan 无贴图 3D 场景。
- 先运行 `tools/linux/test-player.ps1` 检查场景、SPIR-V 和 WBC。实际呈现须在 Linux 设备上另验。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/linux/SKILL.md` 或 `platformSkillOverrides.linux`；模块开关：`platformModules.linux`。
- 触摸/指针输入：宿主接入时把 X11/Wayland/evdev 触点统一喂入 `packages/touch-framework`；手势与摇杆状态机不在宿主侧重复实现。
