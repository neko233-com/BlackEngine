## Why

BlackEngine 需要一个内置的纯 Wang 3D 建模工具入口：独立公共仓库 `vbuilder`（自研 `vbuilder-pipe` 管道语言、`.vbuilder` 文件、CLI + GUI，竞品定位参考 `Bndrwe/bob` 但不使用其语言规范，面向替代 Blender 的 Agent/人工建模工作流）。Agent 在项目里加载默认技能时应能拿到该 skill，并自动把 `vbuilder` git 仓库拉取到 BlackEngine 兄弟目录、用当前 Wang Release 编译器缓存构建，而不是让每个项目各自手写 clone 路径或覆盖用户未提交改动。

## What Changes

- 新增 BlackEngine 默认 skill `skills/vbuilder/SKILL.md`，并同步物化到本仓 `.opencode/skills/vbuilder/SKILL.md`。
- 新增 `tools/ensure-vbuilder.ps1`：独立兄弟仓 clone / fetch / 干净 `main` 分支 `ff-only` 拉取、origin 与独立 git 目录核验、脏工作区与非 `main` 分支保护、`Invoke-BeBuildBin` 内容寻址缓存构建与 `spec` 冒烟，输出单行 JSON。
- 新增 `tools/default-skills.ps1`（`List` / `Ensure` / `Materialize`），在线 `Materialize` 先自动拉取再写项目 `.opencode/skills`，`-Offline` 只复制文件不触网。
- 接入 `be skill` 与 `be vbuilder` CLI、`templates/PROJECT-AGENTS.md` 与 `PROJECT-DESKTOP-AGENTS.md` 模板说明、Core/Full 桌面发行清单（`scripts/desktop-distribution.ps1`）。
- 不改动 `tools/templates.ps1 -Action Create` 的“List/Create 不执行外部进程”契约。
- 新增 `tools/test-vbuilder-skill.ps1` 覆盖本地 git 远端全生命周期与发行清单。

## Capabilities

- New capability: `vbuilder-default-skill`

## Impact

- 触及 `skills/vbuilder/`、`.opencode/skills/vbuilder/`、`tools/ensure-vbuilder.ps1`、`tools/default-skills.ps1`、`tools/be.ps1`、`scripts/desktop-distribution.ps1`、`templates/PROJECT-*.md`、`opencode.json`、`docs/vbuilder-skill.md` 与 `README.md`。
- 默认拉取远端：`https://github.com/neko233-com/vbuilder.git`（公开，可用 `-RepoUrl` 覆盖）；镜像：`https://github.com/luodoctor/vbuilder`。
- 不新增 Python、Rust 或 C/C++ 代码；引擎核心模拟与渲染路径不变。
