---
name: using-blackengine-skills
description: BlackEngine 官方引擎技能入口与路由。用于任何 BlackEngine 或 Wang 游戏/引擎任务：判断该加载哪个官方引擎技能、专家团子 Agent 如何分工、各种 Agent 宿主怎么调用技能与工具。新系统先在这里选技能，再读项目现有代码。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
  module: BlackEngine-agent-skills
---

# Using BlackEngine Skills

BlackEngine 官方引擎技能包。每条技能是一份按需加载的领域知识：`name` + `description` 常驻列表，匹配任务后才读 `SKILL.md`，细节页（`references/`）用到再读。

本技能只负责**选技能、分工、调用和收尾**，不替代领域技能。

## 1. 先判断任务类型

| 情形 | 从哪里开始 |
| --- | --- |
| 新系统，或需求/架构未定 | `blackengine-design-grill`，定案后按领域技能实现 |
| 新建工程、模板、工程结构、身份 | `blackengine-project-setup` |
| 写或改 Wang 源码、接口、数据布局 | `blackengine-wang-patterns` |
| 改场景、游戏设置、Prefab、用 Editor Agent | `blackengine-editor-agent` |
| GPU 玩法工程、`gameplay.wang`、Frame API v2 | `blackengine-gameplay-frame` |
| UI、HUD、布局、字体、虚拟列表 | `blackengine-ui` |
| 美术命名、尺寸规范大纲、Prefab 拼图/背景/图标登记、外包验收 | `blackengine-art-spec` |
| 音频命名（bgm/voice/sfx）、mp3 规范、三张配置表、Demo 占位与外包 | `blackengine-audio-spec` |
| 渲染、Shader、后处理、VFX、性能档位 | `blackengine-rendering` |
| 物理、碰撞、空间查询 | `blackengine-physics` |
| 键鼠、手柄、触摸、输入动作 | `blackengine-input` |
| 混音、音频、语音、波形 | `blackengine-audio` |
| 存档、配置、事件、业务模块、本地化 | `blackengine-save-data` |
| 背包、掉落、Buff、任务、属性、伤害、卡池、FSM、补间、对话、剧情 | `blackengine-gameplay-libraries` |
| 导出 Player、小游戏、平台模块、签名更新、SDK | `blackengine-platform-export` |
| 测试、验收、证据、回归范围 | `blackengine-testing` |
| 性能、预算、构建缓存、裁切 | `blackengine-optimization` |
| 排错、诊断、定位失败 | `blackengine-debugging` |
| 代码审查、提交前检查 | `blackengine-code-review` |
| 写官方模块/包/仓库集成 | `blackengine-module-development` |
| 教学、边做边讲 | `blackengine-mentor` |
| 跨引擎完整游戏制作、数值、美术、多 Agent 排期 | `game-creator` |
| 设备适配、折叠屏、安全区、输入恢复 | `device-adaptation` |
| 中文 UI、HUD、道具、稀有度、对白文案 | `chinese-game-copy` |
| 3D 建模、校验、导出 GLB/OBJ/STL | `vbuilder` |
| 精简沟通、提交信息、评审话术、压缩记忆文件 | `caveman` 系列 |
| 制作排期、岗位交付、验收清单、多模型协作 | `pm-*` 系列 |

完整索引（含全部 `blackengine-*`、`pm-*`、`caveman*` 与可选 `godot-prompter` 包）：[references/skill-index.md](references/skill-index.md)。

## 2. 加载规则

- **动手开发新系统前，先加载对应领域技能。** 改已有系统时先读项目代码；只有要替换/重设计、或用户点名要某个模式时才加载领域技能。
- **不要凭记忆套 Godot/Unity API。** BlackEngine 是纯 Wang 引擎，不是 Unity 兼容层，也没有 C# 运行时。引擎版本事实以 BlackEngine 仓库的 `docs/` 与代码为准。
- **只加载当前任务相关的技能和 references。** 不要把整套技能一次读入。
- **开工先报选择**：一句话说明用哪个技能/模式、放弃了什么替代方案以及原因；用户要求决策时再进入 `blackengine-design-grill`。
- **先确认引擎根目录**：下文 `<engine>` 指可信的 BlackEngine checkout 或安装目录。开发宿主需要 `pwsh` 7.7+ 与当前 Wang Release 编译器（`Get-Wang` 解析；可设 `WANG_EXE`）。
- **不要对不可信工程执行代码、构建或技能脚本。** 不要自动 init / commit / push 用户仓库。

### 平台工具映射

技能正文用通用的“读文件 / 执行命令 / 搜索”等说法。各宿主的具体工具名见 [references/host-tools.md](references/host-tools.md)（Claude Code、Codex、Cursor、OpenCode、GitHub Copilot、Gemini CLI 等）。

### 项目级安装与更新

本技能包由 `BlackEngine-agent-skills` 模块提供：

```powershell
# 一键导入到工程（默认写入 .agents/skills 与 .opencode/skills）
pwsh -NoProfile -File <module>/tools/skills.ps1 import <project> --agents universal,opencode
# 多个 Agent 宿主一次到位
pwsh -NoProfile -File <module>/tools/skills.ps1 import <project> --agents all
# 自动更新（干净 main 快进 + 重新导入，不覆盖本地已改技能）
pwsh -NoProfile -File <module>/tools/skills.ps1 update <project>
```

BlackEngine 仓库内置并默认启用该模块：`pwsh -NoProfile -File <engine>/tools/be.ps1 skill import <project> --agents all` 等价于上面的导入。宿主目录表见 [references/host-tools.md](references/host-tools.md)。

## 3. 专家团（子 Agent 分工）

主 Agent 是制作人兼集成负责人：定目标和共享契约、排序、集成、最终验收。可并行时，把独立工作交给子 Agent，并给它们：任务、相关技能名与路径、共享契约、验收标准和文件写入范围。

| 角色 | 参考技能 | 负责 |
| --- | --- | --- |
| 路由 / 主控 | `using-blackengine-skills` | 选技能、拆任务、整合证据 |
| 策划 / 系统设计 | `game-creator`、`blackengine-gameplay-libraries` | 规则、数值、进度、验收例 |
| 技术总监 / 架构 | `blackengine-wang-patterns`、`blackengine-module-development` | 模块边界、契约、确定性 |
| 引擎程序 | `blackengine-gameplay-frame`、`blackengine-physics`、`blackengine-input` | 玩法循环、物理、输入 |
| UI / UX | `blackengine-ui`、`device-adaptation`、`chinese-game-copy` | 布局、适配、文案 |
| 渲染 / 技术美术 | `blackengine-rendering`、`vbuilder` | 材质、Shader、VFX、模型 |
| 音频 | `blackengine-audio` | 混音、音效、语音 |
| 存档 / 数据 | `blackengine-save-data` | 存档、配置、事件、热更设置 |
| 平台 / 发布 | `blackengine-platform-export` | 各端导出、签名、更新 |
| QA / 独立验收 | `blackengine-testing`、`blackengine-debugging` | 复现、回归、证据 |
| 代码审查 | `blackengine-code-review` | 红线与风险检查 |
| 制作管理 | `pm-*` | 排期、岗位交付、验收清单 |

每个子 Agent 只写自己被分配的文件；同一文件只设一位写入者。没有子 Agent 能力时按同样交接点串行执行并如实说明。

## 4. 推荐工作循环

1. **定位**：读工程 `AGENTS.md`、`blackengine.project.json`、`game.settings.json`、`player.settings.json` 和现有代码；确认引擎版本、目标平台、已实现/未实现状态。
2. **选技能**：按上表加载 1–3 个领域技能及其必要 references；需要架构取舍时先 `blackengine-design-grill`。
3. **局部实现**：只改相关文件，沿用项目现有命名、版本与数据布局；不引入第二套时钟或随机源。
4. **局部验证**：先跑受影响的 `wang check`、`wang test <file>`（VM 与 `--native`）和定向 `tools/test-<area>.ps1`；再按需跑 `templates.ps1 -Action Test`、构建或截图验收。
5. **完整验收与交付**：所有约定功能接入后再做完整回归 / 视觉验收；汇报改动范围、命令与结果、耗时、未验证项和风险。未验证项不要勾选。

## 红线（动手前自检）

| 想法 | 现实 |
| --- | --- |
| “我知道 CharacterBody3D / MonoBehaviour 怎么写” | BlackEngine 没有这些类。先读对应 `docs/` 和 Wang 示例。 |
| “先按经验写，跑不通再查技能” | 新系统会固化架构。先加载匹配技能，再写第一行。 |
| “顺手升级/改写模板或场景二进制” | 模板有 SHA-256 清单，场景用 CLI 修订协议修改；不手改生成物。 |
| “这个平台应该也能跑” | 只报实测过的平台；源码导出不等于实机/安装验证。 |
| “这个测试比较慢，跳过吧” | 失败或被跳过必须如实记录，不能把未跑当通过。 |
