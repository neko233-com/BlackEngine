---
name: blackengine-wechat-minigame
description: BlackEngine 微信小游戏平台模块内置技能；平台模块激活时自动加载，可被项目 platform-skills/wechat-minigame/SKILL.md 覆盖。
---
# BlackEngine 微信小游戏平台技能

- 运行时固定为 **hybrid AOT + wanglib 解释**：宿主用 AOT/embed 桥接，玩法逻辑打成 `gameplay.wanglib`，不生成 C++ 源码。
- 导出目标：`wechat`（竖屏、Canvas 2D/WebGL、触摸映射、左上 `lang` 热区）。
- 模块激活生命周期：`register -> load -> resolveSkill -> activate -> ready`；停用触发 `deactivate`。
- 覆盖内置技能：在项目创建 `platform-skills/wechat-minigame/SKILL.md`，或在 `blackengine.project.json` 的 `platformSkillOverrides.wechat-minigame` 指定项目内路径。
- 模块开关：`platformModules: { "wechat": true }`（也支持数组或 `wechatMiniGame` 别名）；显式 `false` 时不激活。
- 导出验收以 `platform-modules.json` 与包内 `platform-skills/wechat-minigame/SKILL.md` 为准；宿主与 IDE 真机验证需另跑。
- 触摸输入：`wx.onTouchStart/Move/End/Cancel` 统一喂入 `packages/touch-framework`（左上原点 + 毫秒时间戳）；不在小游戏宿主侧重复实现手势状态机。

## 多个 AppID 和 3D 项目

- 每套配置放在项目的 `config/minigame/wechat/<名称>.json`，只包含一个 `wechat` 对象。通过 `tools/mini-game.ps1 -Platform wechat -Project <项目> -Profile <名称>` 选择。文件只存 AppID、标题、方向等公开选项。保留原生 `applicationId`。未指定名称时沿用根目录的 `minigame.settings.json`。
- 已实现绘制指令接口的 3D 项目优先使用项目的 `tools/build-wechat.ps1`。引擎的 `-DisplayPack` 接收已编译的 Wang 会话、设备模块和本地资源，详见 `docs/mini-games.md`。WebGL2 使用设备像素，触摸映射到设计坐标，命中与玩法交给 Wang。此类包中的 `player.bin` 是本地 Wang 字节码。平台技能和测试工具留在构建环境。
- 先做 headless 验证，再用 `tools/wechat-ide.ps1` 匹配摘要并打开可信工程。区分 CLI 接收请求、模拟器实际画面和真机性能。验证应记录实际测试范围。不要自动预览上传或发布。
