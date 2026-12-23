## Context

BlackEngine 现有的 skill 约定是项目级 `.opencode/skills/<name>/SKILL.md`（`platform-modules.ps1 -Materialize` 与文档 `docs/unity-parity.md`）。桌面发行包（Core/Full）由 `Get-BeDesktopInputs` 单点决定文件清单，`scripts/windows-release.ps1` 与 `test-windows-release.ps1` 复用该计划。

`vbuilder` 是独立 git 仓库，用户要求放在 BlackEngine 的**兄弟目录**（默认 `../vbuilder`）并由默认 skills 自动拉取。不能复用 `WangFetch`（它只产出去掉 `.git` 的源码包），也不能把 clone/pull 塞进 `templates.ps1 Create`（该入口有零进程执行契约）。

## Decisions

1. **默认 skill 双位置**：源文件唯一真身为 `skills/vbuilder/SKILL.md`；`default-skills.ps1 -Action Materialize -Project <engineRoot>` 将同一份内容原子复制到 `.opencode/skills/vbuilder/SKILL.md`，测试断言 SHA-256 一致。
2. **显式安全拉取器 `ensure-vbuilder.ps1`**：
   - 默认 `RepoDir` 为 BlackEngine 根解析后的 `../vbuilder`；拒绝等于或位于 EngineRoot 内部的路径。
   - 检查所有已存在路径段无 symlink/reparse point；`.git` 必须是真实目录（拒绝 `.git` 文件的 worktree/submodule 形态），且 `git rev-parse --show-toplevel` 等于目标路径。
   - origin 归一化后必须与 `RepoUrl` 匹配，不匹配即拒绝（除非显式 `-AllowForeignOrigin`）。
   - 脏工作区只 fetch 不 merge；非 `main`（或非 `-Branch`）分支不 checkout、不 merge；干净目标分支用 `git merge --ff-only FETCH_HEAD`。
   - 拉取阶段只走 `scripts/guard.ps1` 的 `Invoke-BeProcess`（带期限与槽位锁）；构建走 `Invoke-BeBuildBin -Root <repoDir> -CacheScope vbuilder-cli`，先执行 `wang get .` 同步锁与缓存，编译器统一 `Get-Wang`（当前 Wang Release）。
   - stdout 仅输出一行 `blackengine.vbuilder-ensure/1` JSON。
3. **CLI 分层**：
   - `be skill list|ensure|materialize` 管理默认 skills（`materialize` 默认在线自动拉取，`--offline` 只落地 SKILL.md）。
   - `be vbuilder ensure` 做显式拉取+构建；`be vbuilder <args...>` 转发给已构建二进制时默认 `-NoPull`，避免每次建模调用都联网 fetch（`gui` 子命令使用长时限 28800 s）。
4. **桌面发行与文档**：把 `skills/vbuilder/SKILL.md`、`tools/ensure-vbuilder.ps1`、`tools/default-skills.ps1` 加进 Core/Full 清单；项目模板 AGENTS 文档写明命令而不自动执行。

## Risks / Trade-offs

- 首次 clone+构建需要网络与编译时间；后续相同输入命中 `Invoke-BeBuildBin` 内容寻址缓存。
- 用户若在 `../vbuilder` 有本地未提交修改，自动拉取会跳过 pull 并在 JSON `note` 中说明 `dirty-worktree-pull-skipped`，skill 文档指导先处理本地修改。
