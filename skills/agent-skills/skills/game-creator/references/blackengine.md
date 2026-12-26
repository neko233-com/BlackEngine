# Game Creator on BlackEngine（BlackEngine 适配）

`game-creator` 保持跨引擎，本页只说明在 **BlackEngine + Wang** 工程里如何落到官方引擎技能，不复制引擎 API 细节。

## 先加载官方引擎技能

| 主题 | 引擎技能 |
| --- | --- |
| 选技能 / 专家团 | `using-blackengine-skills` |
| 新建工程、身份、目录 | `blackengine-project-setup` |
| Wang 惯例与确定性 | `blackengine-wang-patterns` |
| GPU 玩法、Frame API v2、输入位 | `blackengine-gameplay-frame` |
| UI / HUD / 虚拟列表 / i18n | `blackengine-ui` |
| 美术命名（img_/bg_/icon_）、尺寸大纲、外包与校验 | `blackengine-art-spec` |
| 音频命名（bgm_/voice_/sfx_）、mp3、三张配置表、Demo 占位 | `blackengine-audio-spec` |
| 渲染、后处理、Shader、VFX | `blackengine-rendering` |
| 物理 | `blackengine-physics` |
| 输入动作、手柄、触摸 | `blackengine-input` |
| 音频与语音 | `blackengine-audio` |
| 存档、配置、事件、热更数据 | `blackengine-save-data` |
| 背包/掉落/Buff/任务/属性/伤害/卡池/FSM/补间/对话/剧情等现成库 | `blackengine-gameplay-libraries` |
| 平台导出与签名更新 | `blackengine-platform-export` |
| 测试与验收 | `blackengine-testing`、`blackengine-code-review` |

## 映射要点

| game-creator 概念 | BlackEngine 落点 |
| --- | --- |
| 固定 Tick / 确定性模拟 | 整数定点（Q16.16 等）、`Step` 纯函数、不读墙钟/随机；见 `docs/frame-api.md`、`docs/physics-core.md` |
| MVC / ECS 边界 | 模拟规则在 `src/` 的 Session/Frame 入口；UI 只读 `Session` 字段与派发命令 |
| 域内多 Agent 协作 | `blackengine-*` 专家团角色卡（`using-blackengine-skills/references/expert-team.md`） |
| 本地存档 / 迁移 | `blackengine-savesystem` / `src/business/Save.wang`；`blackengine-save-data` |
| 事件系统 | `src/business/Events.wang` / 各库事件队列；规则提交后再分发 |
| 业务表 / 热更 | 数据表与资源图（`docs/business-data.md`、`docs/asset-graph.md`、`docs/live-game-settings.md`） |
| 3D 资产 | `vbuilder`（纯 Wang 建模 CLI + GUI，`*.vbuilder`）；或外部 GLB/MMD 导入 |
| 美术资产规范 | `blackengine-art-spec`：`img_{模块}_{uid}` / `bg_{模块}_{uid}.png` / `icon_{模块}_{uid}.png`，工程 `ART_SPEC.md` + `art.spec.json` 尺寸大纲 |
| 音频资产规范 | `blackengine-audio-spec`：`bgm_`/`voice_`/`sfx_` 三类 mp3、`data/audio/{bgm,voice,sfx}.json` 三张表、Demo 只用 id 占位禁止合成音 |
| 平台打包 | `tools/player.ps1 <target> -Project <dir>` 与 `blackengine-platform-export` |

## 演示与模板

- 2D 生存竞技场（GPU 实战）：`templates.ps1 -Action Create -Id demo2d -ScenePreset gameplay`
- 3D 浮空遗迹（GPU 实战）：`templates.ps1 -Action Create -Id demo3d -ScenePreset gameplay`
- 其它官方库示例：`examples/`、`BlackEngine-template-*`（PBR/NPR/CardBattle/AnimGirl/HollowKnight/PlantsVsZombies 等）。

## 验证入口

```powershell
pwsh -NoProfile -File <engine>/tools/templates.ps1 -Action Info -Project <project>
pwsh -NoProfile -File <engine>/tools/templates.ps1 -Action Check -Project <project>
pwsh -NoProfile -File <engine>/tools/templates.ps1 -Action Test -Project <project>
pwsh -NoProfile -File <engine>/tools/player.ps1 <target> -Project <project>
```
