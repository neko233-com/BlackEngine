## ADDED Requirements

### Requirement: 默认 vbuilder skill 随 BlackEngine 提供

BlackEngine SHALL 在 `skills/vbuilder/SKILL.md` 提供默认 skill，并在仓库自身 `.opencode/skills/vbuilder/SKILL.md` 保持字节一致的内容。Skill 内容 MUST 指向 `vbuilder` 自有维护的管道语言 **vbuilder-pipe**（`.vbuilder` 文件、显式 `|>`、可调试 trace/阶段截断、可验证 `check`/`verify`/`mesh_hash`）与 `vbuilder spec`，不得引导 Agent 使用 Sculta-Pipe、`.pipe` 或 Bob-Pipe 语法。

#### Scenario: 本仓默认 skills 可直接加载

- **WHEN** Agent 在 BlackEngine 仓库读取默认 skills
- **THEN** `.opencode/skills/vbuilder/SKILL.md` 存在且与 `skills/vbuilder/SKILL.md` SHA-256 相同

### Requirement: 默认 skills 物化自动拉取独立兄弟仓

`tools/default-skills.ps1 -Action Materialize`（未指定 `-Offline`）SHALL 在写入项目 `.opencode/skills/vbuilder/SKILL.md` 前，先将 `vbuilder` git 仓库同步到 BlackEngine 的兄弟目录 `../vbuilder`（可用参数覆盖远端或路径）。`-Offline` SHALL NOT 发起网络请求或执行构建。

#### Scenario: 在线物化自动 clone 与构建

- **WHEN** 目标兄弟目录不存在且未指定 `-Offline`
- **THEN** 脚本克隆配置的公开仓库、构建 `src/main.wang` native 二进制、冒烟 `vbuilder spec` 并将结果 JSON 写入 `ensure` 字段

#### Scenario: 离线物化只复制文件

- **WHEN** 指定 `-Offline` 执行 `Materialize`
- **THEN** 只生成 `.opencode/skills/vbuilder/SKILL.md` 且 `ensure` 为 null

### Requirement: 自动拉取保护用户修改与仓库独立性

`tools/ensure-vbuilder.ps1` MUST 拒绝位于 EngineRoot 内部、符号链接段、`.git` 文件（worktree/submodule 形态）或 origin 不匹配的目标；存在已跟踪文件修改时 MUST NOT 执行 merge/pull，非目标分支 MUST NOT 切换或拉取。Pull 只允许 `--ff-only`。构建 MUST 使用 `Get-Wang` 选出的 Wang 编译器与内容寻址增量缓存。

#### Scenario: 脏工作区不被覆盖

- **WHEN** 兄弟仓有未提交的已跟踪文件修改且远端存在新提交
- **THEN** 脚本仅 fetch，报告 `note="dirty-worktree-pull-skipped"`，本地 HEAD 与修改内容保持不变

#### Scenario: 错 origin 拒绝拉取

- **WHEN** 目标仓库的 origin 与期望 `RepoUrl` 不一致且未指定 `-AllowForeignOrigin`
- **THEN** 脚本报错退出且不执行拉取

### Requirement: CLI 与桌面发行暴露

BlackEngine CLI SHALL 提供 `be skill list|ensure|materialize` 与 `be vbuilder ...`，且 Core/Full 桌面发行输入 MUST 包含 `skills/vbuilder/SKILL.md`、`tools/ensure-vbuilder.ps1` 与 `tools/default-skills.ps1`。

#### Scenario: 桌面发行计划包含默认技能文件

- **WHEN** 对 `macos-arm64`、`windows-x64`、`linux-x64` 生成 Core 与 Full 计划
- **THEN** 上述三个相对路径同时出现在计划 `files` 与 `inputs` 中
