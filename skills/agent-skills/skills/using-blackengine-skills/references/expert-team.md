# BlackEngine 专家团（Expert Team）

参考多 Agent 游戏工作室（studio orchestrator）与 Godot 专家团的分工方式，按 BlackEngine / Wang 的实际工作面重新划分。主 Agent 是**制作人 + 集成负责人**，不是旁观者：定目标、写共享契约、排序、集成并最终验收。

## 何时启用专家团

- 任务跨越 2 个以上专业（例如“加一套带 UI 的技能系统并导出 Android”）。
- 可并行的独立工作面足够大（设计、实现、验收可以分开）。
- 宿主支持子 Agent / 并行任务。不支持时按同样交接点串行执行。

单点小改（修一个文案、改一个字段、调一个参数）不需要专家团。

## 启动顺序

1. **主 Agent（制作人）**：读 `AGENTS.md`、`blackengine.project.json`、`game.settings.json`、`player.settings.json`；确认引擎版本、目标平台、已实现状态；写出任务清单与共享契约。
2. **路由**：用 `using-blackengine-skills` 的表格为每项任务挑 1–3 个技能。
3. **并行派发**：每份子任务写明：目标、输入文件、可写文件范围、必须加载的技能路径、共享契约、验收命令与停止条件。
4. **集成**：主 Agent 负责合并，不允许子 Agent 跨范围改文件。
5. **独立 QA**：由未参与实现的子 Agent（或主 Agent 换到玩家视角）复跑验收命令并对照证据。

## 角色卡

| 角色 | 主要技能 | 决策权 / 产出 |
| --- | --- | --- |
| 制作人 / 主控 | `using-blackengine-skills`、`pm-coordinator` | 范围、优先级、集成、最终报告 |
| 创意 / 策划 | `game-creator`、`blackengine-gameplay-libraries` | 规则、数值边界、验收例、内容清单 |
| 技术总监 / 架构 | `blackengine-wang-patterns`、`blackengine-module-development` | 模块边界、接口契约、所有权与确定性 |
| 引擎程序（玩法） | `blackengine-gameplay-frame`、`blackengine-input`、`blackengine-physics` | 玩法循环、输入、物理、回放 |
| 界面 / UX | `blackengine-ui`、`device-adaptation`、`chinese-game-copy` | 布局、适配、文案、可读性 |
| 渲染 / 技术美术 | `blackengine-rendering`、`blackengine-art-spec`、`vbuilder` | 材质、Shader、VFX、模型、命名/尺寸大纲、美术预算与验收 |
| 音频 | `blackengine-audio`、`blackengine-audio-spec` | 混音、音效、语音、波形、mp3 规范、三张配置表、占位与外包 |
| 数据 / 存档 | `blackengine-save-data` | 存档、配置、事件、本地化 |
| 平台 / 发布 | `blackengine-platform-export` | 各端导出、平台模块、签名与更新 |
| QA / 验收 | `blackengine-testing`、`blackengine-debugging` | 复现、回归、证据表、未验证项 |
| 代码审查 | `blackengine-code-review` | 红线、风险、需要补的证据 |
| 排期 / 岗位交付 | `pm-*`（13 个岗位技能） | 计划、交付物、验收清单 |

## 共享契约模板

派发子任务前由主 Agent 填好：

```text
目标：
不做什么（非目标）：
引擎根目录 / 工程目录：
目标平台（仅列本次承诺的）：
可写文件：
只读参考：
必须加载的技能：
  - <module>/skills/<name>/SKILL.md
共享约定（命名 / 数据布局 / 时钟 / 随机源 / 版本）：
验收命令：
证据落到哪里：
未验证项怎么记：
```

## 汇报口径

- 成功：范围、命令、结果（数字 / 哈希）、耗时；有未验证项就并列写出。
- 失败：命令、退出码、相关输出尾部、已排除项、下一步。
- 子 Agent 回报给主 Agent 时同样给出文件路径和验证命令，不写“应该可以”。
