# 官方 Agent Skills 模块（默认启用）

## Why

技能散落在 BlackEngine（`skills/vbuilder`、`.opencode/skills`、`pm/skills`、`platforms/*/SKILL.md`）与外部项目（FlyPet3D 的 `.agents/skills`），无法统一更新，也不能一键装到不同 Agent 宿主。美术/音频缺少可执行的命名与尺寸/占位规范，Demo 容易用随意尺寸或合成音充数。

## What Changes

- 新增独立公开模块仓库 `neko233-com/BlackEngine-agent-skills`（开放 Agent Skills 规范）：22 个官方引擎技能（含 `blackengine-art-spec`、`blackengine-audio-spec`）、FlyPet3D 迁移 3 个技能、BlackEngine 原推荐 28 个技能；可选 `godot-prompter` 包（59 个，默认不导入）。
- Wang CLI + pwsh 薄入口：`list/catalog/validate/import/update/check/verify/ensure`；支持 `universal/opencode/claude/cursor/copilot/codex-dir` 与自定义目录；`skills-lock.json` v2 兼容哈希；自动 ensure（干净 main ff-only）与本地修改保护。
- BlackEngine 默认启用并内置：`tools/agent-skills.json`、`tools/ensure-agent-skills.ps1`、`tools/sync-agent-skills.ps1`、内置快照 `skills/agent-skills/`、vendored CLI `tools/agent-skills-cli/src/`；`tools/default-skills.ps1` 与 `be skill` 扩展为 `list|ensure|materialize|import|update|check|verify`。
- 移除 BlackEngine 内重复的 `skills/vbuilder/` 与 `.opencode/skills/vbuilder`/caveman 源副本；BlackEngine 自身通过模块导入 caveman 族（`skills-lock.json`），`pm/skills` 与 `platforms/*/SKILL.md` 保留为运行期镜像并由 sync `-Check` 校验。
- 桌面发行（Core/Full）纳入模块注册表、内置快照与 vendored CLI。

## Out of Scope

- 不实现任意 Agent 宿主的真实加载验证；只声明目录与开放规范兼容。
- 不修改 `templates.ps1 -Action Create` 的零外部进程契约。
- 不 vendoring `skill233-code2video`（独立仓库，按需从上游安装）。
