## Context

BlackEngine 的既有默认技能只覆盖 `vbuilder`（`skills/vbuilder` + `.opencode/skills/vbuilder`，`default-skills.ps1` 物化并自动 ensure `../vbuilder`）。用户要求：把 FlyPet3D 的 skills（game-creator、device-adaptation、chinese-game-copy、GodotPrompter）与 BlackEngine 自己推荐的 skills 全部挪进独立模块，模块公开在 `neko233-com/BlackEngine-agent-skills`，支持自动更新、一键导入项目级给多种 Agent 使用，并让 BlackEngine 默认启用并内置。

## Decisions

1. **单一技能源**：模块仓库 `BlackEngine-agent-skills` 为唯一源。core 包 53 个技能（22 官方引擎技能、3 迁移技能、28 推荐技能）；`godot-prompter` 59 个参考技能放 `packs/`（`default:false`）。
2. **Agent Skills 规范**：每技能一个目录 + `SKILL.md`（`name` 与目录同名、≤64；`description` ≤1024；可选 `license`/`metadata`）；`references/assets/scripts` 按需。`tools/skills.ps1 validate` 检查 frontmatter、名称、大小、相对链接与 catalog 是否过期。
3. **CLI 分层**：核心 `src/*.wang`（纯 Wang：frontmatter 解析、skills v2 `computedHash`、catalog、import/update/verify、锁文件）；`tools/skills.ps1` 只定位 Wang/git、设置 `WANG_SANDBOX` 并转交。
4. **一键导入与多 Agent 目录**：`agents.json` 定义 `universal`（`.agents/skills`，别名 codex/gemini/windsurf/cline/roo/amp/goose/trae/qwen）、`opencode`（`.opencode/skills`）、`claude`（`.claude/skills`）、`cursor`（`.cursor/skills`）、`copilot`（`.github/skills`）、`codex-dir`（`.codex/skills`）与 `--dirs`；默认 `universal,opencode`。
5. **锁与安全**：工程 `skills-lock.json` version 2，`computedHash` 按 open skills CLI 算法（文件路径+字节长度+内容，文本 CRLF→LF，跳过 metadata.json/.git/__pycache__/__pypackages__，按 UTF-8 路径字节排序）。`import`/`update` 预检全部目标：不存在的 install、与源一致 unchanged、等于锁中哈希的旧版 update、存在本地修改或未登记目标 conflict（`--force` 才覆盖）；目标为链接/非目录直接 blocked；逐文件原子写并移除源中已不存在的旧文件。
6. **自动更新**：`update`/`check` 在本模块为干净 `main` 且 origin 为官方仓库时执行 `git fetch + merge --ff-only`（脏工作区/非 main/异常 origin 跳过并报告）；`--offline`/`--no-pull` 跳过。模块缺省位于兄弟目录 `../BlackEngine-agent-skills`。
7. **BlackEngine 默认启用并内置**：`tools/agent-skills.json`（`enabled:true`）登记模块；`default-skills.ps1` 优先委托兄弟模块 checkout 的 CLI，缺失时用内置快照 `skills/agent-skills/` + vendored CLI `tools/agent-skills-cli/src/`（离线可用，桌面 Core/Full 随包）；`sync-agent-skills.ps1` 从模块同步快照/CLI 并核对 `pm/skills`、`platforms/*/SKILL.md` 镜像。`blackengine.project.json` 的 `agentSkills:false` 可关闭单工程。
8. **兼容**：旧 `be skill materialize` 保留（等价 `import`）；选中 vbuilder 且非 offline 时仍先 `ensure-vbuilder.ps1` 并在输出 JSON 附 `ensure` 字段；`be vbuilder` 行为不变。
9. **美术规范**：`img_{模块}_{uid}`（Prefab 拼件）、`bg_{模块}_{uid}.png`（背景）、`icon_{模块}_{uid}.png`（动态加载）；工程维护 `ART_SPEC.md` + `art.spec.json` 尺寸大纲，未登记/未批准例外不得进仓；`check-art-spec.ps1` 校验命名、类别、允许尺寸、文件存在与 PNG 尺寸。
10. **音频规范**：`bgm_`/`voice_`/`sfx_` 三类默认 mp3；`data/audio/{bgm,voice,sfx}.json` 三张配置表；每条必填 `usage`（使用画面）与 `venue`（场地）；Demo 禁止合成音/程序 beep，默认 `placeholder:true` 只用 id 占位；外包清单 `[ ]`→`[x]` 仅备注完成，不等于引擎验收；`check-audio-spec.ps1` 校验 schema、命名、必填字段、mp3 头与占位一致性。

## Risks / Trade-offs

- 模块与内置快照存在一份受控副本：由 `sync-agent-skills.ps1 -Check` 与 `test-agent-skills.ps1` 防漂移；桌面清单由 `Get-BeAgentSkillsInputs` 枚举，新增/删除技能后需重新同步并跑发行测试。
- 首次使用需要 Wang 编译器（BlackEngine 开发宿主已要求）；模块技能本身是纯文本，不执行任何脚本。
- `skills-lock.json` 兼容 `computedHash` 与 `skillPath/source/commit`，但多出的 `dirs/agents/pack/manager` 字段仅本模块使用；不声称与 `npx skills` 全功能互通。
- 仅目录/规范兼容，不等于每个 Agent 宿主实际加载验证。
