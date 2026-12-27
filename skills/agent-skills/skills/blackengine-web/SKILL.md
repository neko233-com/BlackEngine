---
name: blackengine-web
description: BlackEngine Web 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Web 平台技能

- 浏览器用单线程 Wasm 宿主运行 Wang 玩法，场景更新在帧预算内分步处理。
- 渲染：WebGPU 优先、WebGL2 回退；通过 `canvas.dataset.graphics` 与状态接口读取实际后端，不伪装结果。
- 用 `tools/player.ps1 web -Project <dir>` 导出。显式 `-GraphicsBackend webgpu` 禁用自动回退，`-GraphicsBackend webgl2` 跳过 WebGPU 探测。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/web/SKILL.md` 或 `platformSkillOverrides.web`；模块开关：`platformModules.web`。
- 触摸/指针输入：浏览器 Pointer Events 统一喂入 `packages/touch-framework`；手势与摇杆状态机不在 JS 宿主侧重复实现。
