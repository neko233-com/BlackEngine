---
name: blackengine-web
description: BlackEngine Web 平台模块内置技能；平台模块激活时自动加载，可被项目覆盖。
---
# BlackEngine Web 平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：Wasm 宿主承载引擎与 AOT 桥，玩法由 `gameplay.wanglib` 解释加载，不生成旧 C++ emitter 源码。
- 渲染：WebGPU 优先、WebGL2 回退；通过 `canvas.dataset.graphics` 与状态接口读取实际后端，不伪装结果。
- 导出：`tools/player.ps1 web -Project <dir>` / `tools/pack-web.ps1`；当前旧 Wasm 链路待迁移 `wang-embed` wasm 宿主，迁移前入口显式报 retired。
- 生命周期：`register -> load -> resolveSkill -> activate -> ready`，停用触发 `deactivate`。
- 项目覆盖：`platform-skills/web/SKILL.md` 或 `platformSkillOverrides.web`；模块开关：`platformModules.web`。
- 触摸/指针输入：浏览器 Pointer Events 统一喂入 `packages/touch-framework`；手势与摇杆状态机不在 JS 宿主侧重复实现。
- 共享基础库：统一使用引擎包 `packages/shared-core`（`BlackEngine-SharedCore`）的确定性 RNG、固定步长时钟、输入边沿、事件总线与存档信封；官方 19 个纯 Wang 基础库（定点/空间/寻路/噪声/序列化/压缩/文本/行为树/ECS/回放等）位于 `packages/`，宿主不重复实现。
