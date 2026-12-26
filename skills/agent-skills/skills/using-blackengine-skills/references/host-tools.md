# Agent 宿主与目录映射

本技能包遵循开放 Agent Skills 规范（`SKILL.md` + 可选 `scripts/`、`references/`、`assets/`）。所有宿主读取**同一份**技能目录，只是扫描路径不同。

## 一键导入的目标目录

`tools/skills.ps1 import <project> --agents <列表>` / `be skill import` 支持：

| Agent 目标 | 别名 | 工程级目录 | 读取它的宿主 |
| --- | --- | --- | --- |
| `universal` | `codex`, `gemini`, `qwen`, `windsurf`, `cline`, `roo`, `amp`, `goose` | `.agents/skills/` | Codex、Cursor、OpenCode、GitHub Copilot、Gemini CLI、Amp、Cline、Roo Code 等 |
| `opencode` | — | `.opencode/skills/` | OpenCode；BlackEngine 历史默认路径 |
| `claude` | `claude-code` | `.claude/skills/` | Claude Code |
| `cursor` | — | `.cursor/skills/` | Cursor |
| `copilot` | `github-copilot` | `.github/skills/` | GitHub Copilot |
| `codex-dir` | — | `.codex/skills/` | 兼容读取 `.codex/skills/` 的宿主 |
| `all` | — | 以上全部目录 | 一次到位 |

- 默认导入目标：`universal` + `opencode`（`--agents` 可覆盖）。
- 目录是**工程级副本**（copy 模式），提交到版本库后团队所有人生效。
- 需要自定义目录时用 `--dir <相对目录>`（可重复）；`--dry-run` 只列出计划。
- 技能清单与校验值写到工程根 `skills-lock.json`（兼容 `skills` CLI v2 的 `computedHash` 算法）；`update` / `verify` 以此为准。

## 各宿主的调用方式

| 宿主 | 自动触发 | 手动调用 | 备注 |
| --- | --- | --- | --- |
| Claude Code | 匹配 `description` 自动加载 | `/skill-name` 或 `Skill` 工具 | 项目技能在 `.claude/skills/` |
| Codex CLI / IDE | 匹配 `description` 自动加载 | `/skills` 或 `$skill-name` | 扫描 `.agents/skills/`；CLI 默认只列技能名 |
| Cursor | 匹配 `description` 自动加载 | `/skill-name` | `.cursor/skills/` 与 `.agents/skills/` 都会读取 |
| OpenCode | 匹配 `description` 自动加载 | `/skills` 或按技能名 | `.opencode/skills/`、`.claude/skills/`、`.agents/skills/` |
| GitHub Copilot | 匹配 `description` 自动加载 | 在聊天中引用技能 | `.github/skills/` 与 `.agents/skills/` |
| Gemini CLI | 匹配 `description` 自动加载 | `/skills` | `.agents/skills/` |
| 其他兼容宿主 | 读取 `.agents/skills/` | — | 见 [agentskills.io/clients](https://agentskills.io/clients) |

## 工具名对照

技能正文只描述动作，不绑定某个宿主的工具名：

| 动作 | Claude Code | Codex | Cursor | OpenCode | Copilot |
| --- | --- | --- | --- | --- | --- |
| 读文件 | `Read` | shell `cat`/读文件工具 | `Read` | `read` | 读文件工具 |
| 搜索内容 | `Grep` | `rg` / 搜索工具 | `Grep` | `grep` | 搜索工具 |
| 执行命令 | `Bash` | shell 工具 | `Shell` | `bash` | 终端工具 |
| 改文件 | `Edit` / `Write` | `apply_patch` | `Edit` | `edit` / `write` | 编辑工具 |
| 子 Agent | `Task` | 子任务/并行工具 | 子 Agent | `task` | 委派工具 |
| 提问 | `AskUserQuestion` | 直接提问 | 提问工具 | `question` | 提问 |

命令示例统一用 `pwsh -NoProfile -File <script>`（PowerShell 7.7+），Windows / macOS / Linux 通用。不要改成 Windows PowerShell 5.1 或 `cmd`。
