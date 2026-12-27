---
name: blackengine-macos
description: BlackEngine macOS 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine macOS 平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：AppKit/Metal 宿主承载 AOT 桥，玩法由 `gameplay.wanglib` 解释加载。
- 在 Apple Silicon 上用 `tools/player.ps1 macos -Project <dir>` 构建。须有带 Metal 接口的锁定 wang-gui 版本和匹配的 Wang Embed。当前支持无贴图、无音频库的主场景。
- 模拟器/构建主机验收与 iOS `.app` 区分；iOS 测试使用 `.app`，不使用 `.ipa`。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/macos/SKILL.md` 或 `platformSkillOverrides.macos`；模块开关：`platformModules.macos`。
- 触摸/指针输入：宿主接入时把 AppKit 指针/触摸事件统一喂入 `packages/touch-framework`；手势与摇杆状态机不在宿主侧重复实现。
