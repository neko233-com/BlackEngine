# 官方 Agent Skills 模块（默认启用）

BlackEngine 官方技能统一维护在独立公开仓库 [`neko233-com/BlackEngine-agent-skills`](https://github.com/neko233-com/BlackEngine-agent-skills)（MIT），并按开放 Agent Skills 规范提供 `SKILL.md` + `references/` / `assets/` / `scripts/`。BlackEngine 默认启用该模块，不再在引擎内重复维护技能源文件。

## 组成

| 位置 | 作用 |
| --- | --- |
| `../BlackEngine-agent-skills` | 模块 checkout（兄弟目录，可 git 更新）；存在时优先使用 |
| `skills/agent-skills/` | 引擎内置快照：core 包 53 个技能 + 精简 `module.json` / `catalog.json` / `agents.json` / `provenance.json` / `snapshot.json`；离线与桌面发行使用 |
| `tools/agent-skills-cli/src/` | 内置快照使用的 Wang CLI 核心（`main/Util/Hash/Catalog/Project.wang` 的 vendored 副本） |
| `tools/agent-skills.json` | 模块注册表（repo、branch、enabled、siblingDir、builtinDir、cliDir、默认 packs/agents） |
| `tools/default-skills.ps1` | 默认技能入口（委托模块 CLI 或内置快照） |
| `tools/ensure-agent-skills.ps1` | 同步模块 checkout（默认兄弟目录 `../BlackEngine-agent-skills`；干净 main `ff-only`，脏工作区/非 main/非官方 origin 跳过并说明） |
| `tools/sync-agent-skills.ps1` | 维护：把模块 core 包同步到内置快照与 vendored CLI；`-Check` 只校验 |
| `tools/test-agent-skills.ps1` | 回归：注册表、快照、内置导入/校验、模块委托、`agentSkills:false` 关闭、桌面发行清单 |

core 包内容（53）：22 个官方引擎技能（含 `blackengine-art-spec`、`blackengine-audio-spec`）、FlyPet3D 迁移 3 个（`game-creator`、`device-adaptation`、`chinese-game-copy`）、BlackEngine 原推荐 28 个（`vbuilder`、caveman 族 5 个、`pm-*` 13 个、平台内置技能镜像 9 个）。可选包 `godot-prompter`（59 个，MIT）不进入内置快照，可在模块 checkout 存在时用 `--packs godot-prompter` 导入。

`pm/skills/*` 与 `platforms/*/SKILL.md` 仍是运行期/PM 打包所需路径，内容与模块镜像保持一致；`sync-agent-skills.ps1 -Check` 会核对这些镜像。

## 常用命令（BlackEngine 根目录，pwsh 7.7+）

```powershell
$be = './tools/be.ps1'
& $be skill list                                   # 默认技能目录（source=module 或 builtin）
& $be skill import ../MyGame                       # 一键导入：.agents/skills + .opencode/skills
& $be skill import ../MyGame --agents all          # 另含 .claude/.cursor/.github/.codex/skills
& $be skill import ../MyGame --packs godot-prompter --skills shader-basics
& $be skill import ../MyGame --dirs .custom/skills --dry-run
& $be skill materialize ../MyGame                   # 兼容旧入口（= import）
& $be skill update ../MyGame                        # 先 ensure 模块，再重新导入未改动的副本
& $be skill update ../MyGame --check                # 只检查可用更新/本地修改
& $be skill verify ../MyGame                        # 校验已安装技能与 skills-lock.json
& $be skill ensure                                  # 仅同步模块 checkout
& $be skill list --builtin                          # 强制使用内置快照（离线诊断）
```

- 默认目标：`universal`（`.agents/skills`）与 `opencode`（`.opencode/skills`）；`--agents` 可传 `all` 或逗号列表（`universal,opencode,claude,cursor,copilot,codex-dir`）。
- 工程 `skills-lock.json`（version 2，兼容 `computedHash` 算法）记录来源、commit、pack、agents、dirs 与哈希。
- 本地修改过的技能副本：`update` / `import` 默认拒绝并列出冲突；`--force` 才覆盖。
- 在线 `import`/`materialize` 选中 `vbuilder` 时会先执行 `ensure-vbuilder.ps1`（保留原有 `../vbuilder` 自动拉取与构建）；`--offline` 跳过。
- 工程 `blackengine.project.json` 写 `"agentSkills": false` 可显式关闭本工程的导入/更新；缺省开启。

## 内置技能要点

- **美术规范**（`blackengine-art-spec`）：`img_{业务模块}_{uid}`（拼 Prefab 部件）、`bg_{业务模块}_{uid}.png`（背景）、`icon_{业务模块}_{uid}.png`（动态加载资源）；工程必须维护 `ART_SPEC.md` + `art.spec.json` 尺寸大纲；随技能提供 `scripts/check-art-spec.ps1` 与外包清单模板（`[x]` 仅备注完成）。
- **音频规范**（`blackengine-audio-spec`）：`bgm_` / `voice_` / `sfx_` 三类，默认统一 mp3；三类各一张配置表 `data/audio/bgm.json`、`voice.json`、`sfx.json`；每条备注使用画面（`usage`）与场地（`venue`）；Demo 禁止合成音/程序 beep 代替真实音频，默认 `placeholder: true` 只用 id 占位；随技能提供 `scripts/check-audio-spec.ps1` 与外包清单模板。
- 完整技能索引：`../BlackEngine-agent-skills/skills/using-blackengine-skills/references/skill-index.md`（内置快照同路径）。

## 同步与维护

```powershell
# 模块内容更新后（先推送模块仓库），同步到 BlackEngine 内置快照与 vendored CLI
pwsh -NoProfile -File tools/sync-agent-skills.ps1
pwsh -NoProfile -File tools/sync-agent-skills.ps1 -Check
# 回归
pwsh -NoProfile -File tools/test-agent-skills.ps1
pwsh -NoProfile -File tools/test-vbuilder-skill.ps1
pwsh -NoProfile -File tools/test-desktop-distribution.ps1
pwsh -NoProfile -File tools/test-windows-release.ps1
```

桌面发行（Core/Full）由 `scripts/desktop-distribution.ps1` 纳入 `tools/agent-skills.json`、`tools/ensure-agent-skills.ps1`、`tools/agent-skills-cli/src/*` 与 `skills/agent-skills/**`。`templates.ps1 -Action Create` 仍保持零外部进程契约，创建工程后由 Agent 按模板 `AGENTS.md` 执行 `be skill import`。

## 复验记录（2026-12-26）

- 模块仓库：`https://github.com/neko233-com/BlackEngine-agent-skills`（public，`main`，annotated tag `v0.1.0` + GitHub Release）。分三次阶段推送：`94dbbef`（技能与配置）、`cff8be4`（Wang CLI + 测试）、`795192e`（文档 + v0.1.0）。
- 模块内验证：`validate` 112 技能 0 错误；Wang `tests/Hash.test.wang` 3/3、`tests/Catalog.test.wang` 2/2（VM 与 `--native`）；`tools/test-skills.ps1` 36 断言通过（导入/多 Agent/更新/冲突保护/美术/音频校验器/项目 `agentSkills:false`）。
- 在线 ensure：`tools/ensure-agent-skills.ps1 -Action Ensure` 从真实 GitHub clone（`795192ea`）→ 二次 Ensure `action=current`；从该 checkout 导入并将 `795192ea` 写入锁，`verify` 通过。
- BlackEngine 回归：`tools/test-agent-skills.ps1` 13 断言、`tools/test-vbuilder-skill.ps1` 16 断言、`tools/test-desktop-distribution.ps1`（10 计划）、`tools/test-windows-release.ps1`、`tools/test-platform-modules.ps1`（12）、`tools/test-plugin-tags.ps1`（20 断言 / 425 条目，补齐 `tools/agent-skills-cli/tags.csv` 与 `tools/wechat-mcp/tags.csv` 自标签）、`tools/test-templates.ps1 -CreateOnly`（demo2d/demo3d + 拒绝路径）、`scripts/test-wang-resolver.ps1` 通过。
- 未验证：桌面 Full 实包构建/安装后从内置快照导入并启动（未打包安装）；实体 Agent 宿主实际加载仅声明目录与开放规范兼容。
