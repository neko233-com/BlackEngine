## ADDED Requirements

### Requirement: 官方技能模块默认启用并内置
BlackEngine SHALL 在 `tools/agent-skills.json` 登记 `neko233-com/BlackEngine-agent-skills`（`enabled:true`、sibling `../BlackEngine-agent-skills`），并在 `skills/agent-skills/` 提供 core 包内置快照（`module.json`、`catalog.json`、`agents.json`、`provenance.json`、`snapshot.json`、53 个技能）与 `tools/agent-skills-cli/src/` 的 Wang CLI 副本；`tools/default-skills.ps1` 存在兄弟模块 checkout 时委托其 CLI，缺失时使用内置快照离线工作。

#### Scenario: 离线内置导入
- **WHEN** 没有兄弟模块 checkout 且执行 `be skill import <project> --builtin --agents universal --skip-vbuilder`
- **THEN** 将 core 包 53 个技能复制到 `<project>/.agents/skills/<name>/`，写出 `skills-lock.json`（version 2），`be skill verify <project>` 通过

#### Scenario: 桌面发行包含内置模块
- **WHEN** 对 `macos-arm64`、`windows-x64`、`linux-x64` 的 Core 与 Full 生成发行计划
- **THEN** 计划文件的 `files` 与 `inputs` 包含 `tools/agent-skills.json`、`tools/ensure-agent-skills.ps1`、`tools/default-skills.ps1`、`skills/agent-skills/module.json`、`skills/agent-skills/skills/blackengine-art-spec/SKILL.md`、`skills/agent-skills/skills/blackengine-audio-spec/SKILL.md`、`tools/agent-skills-cli/src/main.wang`

### Requirement: 一键导入多种 Agent 宿主
`be skill import` SHALL 按 `agents.json` 写入默认 `universal`（`.agents/skills`）+ `opencode`（`.opencode/skills`），支持 `--agents all|列表`（含 `claude`、`cursor`、`copilot`、`codex-dir`）、`--packs`、`--skills`、`--dirs`、`--dry-run`、`--force`。工程 `blackengine.project.json` 的 `"agentSkills": false` SHALL 拒绝导入/更新/校验。

#### Scenario: 全宿主与自定义目录
- **WHEN** 执行 `be skill import <project> --agents all --skills using-blackengine-skills --dirs .custom/skills`
- **THEN** 7 个目标目录都包含 `using-blackengine-skills/SKILL.md`，锁文件记录 7 个 dirs

#### Scenario: 项目显式关闭
- **WHEN** 工程 `blackengine.project.json` 含 `"agentSkills": false` 并执行 `be skill import <project>`
- **THEN** 命令失败且错误说明项目禁用了 agent skills 模块

### Requirement: 自动更新与本地修改保护
`be skill update <project>` / `check` SHALL 在模块为干净 `main` 且 origin 为官方仓库时先 `fetch + merge --ff-only`，随后按 `skills-lock.json` 重新导入；与锁中哈希一致的旧副本 SHALL 被更新，存在本地修改的目标 SHALL 在无 `--force` 时拒绝并列出冲突；`verify` SHALL 报告 modified/missing 并以非零退出。

#### Scenario: 本地修改保护
- **WHEN** 修改 `<project>/.agents/skills/blackengine-audio/SKILL.md` 后执行 `be skill update <project> --offline`
- **THEN** 更新失败且输出 `conflicts` 包含该技能；加 `--force` 后覆盖恢复，`verify` 通过

### Requirement: 美术规范与尺寸大纲
`blackengine-art-spec` SHALL 规定 `img_{业务模块}_{uid}`（Prefab 拼件）、`bg_{业务模块}_{uid}.png`（背景）、`icon_{业务模块}_{uid}.png`（动态加载资源）命名，并要求工程维护 `ART_SPEC.md` + `art.spec.json` 尺寸大纲；未登记或未批准例外的尺寸 SHALL 被 `check-art-spec.ps1` 拒绝。

#### Scenario: 模板与尺寸校验
- **WHEN** 在工程运行 `check-art-spec.ps1` 且模板登记的三个 PNG 尺寸与登记一致
- **THEN** 输出 `ok:true`；把 `icon_shop_001.png` 改为 300×300 后输出 `ok:false` 且错误指出尺寸与登记不符

### Requirement: 音频规范、三张配置表与 Demo 占位
`blackengine-audio-spec` SHALL 规定 `bgm_`/`voice_`/`sfx_` 命名与默认 mp3，三张配置表 `data/audio/{bgm,voice,sfx}.json` 每条必填 `usage`（使用画面）与 `venue`（场地），Demo SHALL 禁止用电子合成音替代真实音频并以 `placeholder:true` 的配置表 id 占位；外包清单 `[x]` SHALL 仅表示备注完成，不代表引擎验收。`check-audio-spec.ps1` SHALL 校验三表、命名、必填字段、mp3 头与占位一致性。

#### Scenario: 占位与真实音频校验
- **WHEN** 三张模板表写入工程，`placeholder:true`
- **THEN** `check-audio-spec.ps1` 输出 `ok:true` 并给出文件未交付警告；把 `bgm_main_001` 改为 `placeholder:false` 且文件缺失时输出 `ok:false`
