---
name: blackengine-windows
description: BlackEngine Windows 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Windows 平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：Win32/D3D12/WGL 宿主通过 AOT 桥接引擎能力，玩法由 `gameplay.wanglib` 解释加载，不再生成旧 C++ emitter 翻译单元。
- 导出：`tools/player.ps1 windows -Project <dir>`；旧宿主待迁移 `wang-embed` 时入口显式报 retired，不静默回退。
- 渲染后端：D3D12（默认）、WGL/GL 兼容路径；输入、音频、热更新资源按模块能力声明。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/windows/SKILL.md` 或 `platformSkillOverrides.windows`；模块开关：`platformModules.windows`。