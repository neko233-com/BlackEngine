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
- 触摸/指针输入：Win32 `WM_POINTER` / `WM_TOUCH` 或鼠标指针消息统一喂入 `packages/touch-framework`；手势与摇杆状态机不在宿主侧重复实现。
- 共享基础库：统一使用引擎包 `packages/shared-core`（`BlackEngine-SharedCore`）的确定性 RNG、固定步长时钟、输入边沿、事件总线与存档信封；官方 19 个纯 Wang 基础库（定点/空间/寻路/噪声/序列化/压缩/文本/行为树/ECS/回放等）位于 `packages/`，宿主不重复实现。
