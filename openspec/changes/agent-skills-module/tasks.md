## 1. 官方技能模块仓库

- [x] 新建公开仓库 `neko233-com/BlackEngine-agent-skills`（MIT）：22 个官方引擎技能（路由/专家团、工程、Wang、Editor、Frame v2、UI、渲染、物理、输入、音频、存档数据、玩法库、平台导出、测试、性能、排障、代码审查、模块开发、设计定案、导师、美术规范、音频规范）。
- [x] 从 FlyPet3D 迁移 `game-creator`（补 BlackEngine 适配）、`device-adaptation`、`chinese-game-copy`；GodotPrompter 59 个技能收入可选 `godot-prompter` 包（MIT，默认不导入）。
- [x] 从 BlackEngine 迁移 `vbuilder`、caveman 族 5 个、`pm-*` 13 个、平台内置技能镜像 9 个。
- [x] 新增 `blackengine-art-spec`（img_/bg_/icon_、ART_SPEC.md + art.spec.json 尺寸大纲、外包清单、`check-art-spec.ps1`）。
- [x] 新增 `blackengine-audio-spec`（bgm_/voice_/sfx_、mp3 默认、三张配置表、Demo 禁用合成音只用 id 占位、usage/venue 备注、[x] 仅备注完成、`check-audio-spec.ps1`）。
- [x] Wang CLI `src/*.wang` + `tools/skills.ps1`：`list/catalog/validate/import/update/check/verify/ensure`；多 Agent 目录 + `--dirs`；`skills-lock.json` v2 兼容哈希；自动 ensure 与本地修改保护。
- [x] 测试：`tests/Hash.test.wang`（对齐 skills CLI 向量）、`tests/Catalog.test.wang`、`tools/test-skills.ps1`（本地 35 断言）。

## 2. BlackEngine 默认启用内置

- [x] `tools/agent-skills.json`、`tools/ensure-agent-skills.ps1`、`tools/sync-agent-skills.ps1`；内置快照 `skills/agent-skills/`（53 技能）与 vendored CLI `tools/agent-skills-cli/src/`。
- [x] `tools/default-skills.ps1` 重写并扩展，`tools/be.ps1 skill` 支持 `list|ensure|materialize|import|update|check|verify`（保留 vbuilder ensure 兼容）。
- [x] 移除引擎内重复的 `skills/vbuilder/`、`.opencode/skills/vbuilder` 与 caveman 源副本；BlackEngine 自身通过模块导入 caveman 族（`skills-lock.json`）；`pm/skills`、`platforms/*/SKILL.md` 作为运行期镜像由 sync `-Check` 校验。
- [x] `scripts/desktop-distribution.ps1` 纳入模块输入（Core/Full、三目标）；`templates/PROJECT-*.md`、`docs/agent-skills.md`、`README.md`、`AGENTS.md`、`docs/interface-lock.md`、`docs/plugin-tags.md` 同步。
- [x] 回归：`tools/test-agent-skills.ps1`（13）、`tools/test-vbuilder-skill.ps1`（16）、`tools/test-desktop-distribution.ps1`（10 计划）、`tools/test-windows-release.ps1`、`tools/test-platform-modules.ps1`（12）、`tools/test-plugin-tags.ps1`（20/425，补齐 `tools/agent-skills-cli/tags.csv` 与既有缺失 `tools/wechat-mcp/tags.csv`）、`tools/test-templates.ps1 -CreateOnly`、`scripts/test-wang-resolver.ps1` 全通过。
- [x] 真实 GitHub 在线 `ensure` 端到端：公开仓 `neko233-com/BlackEngine-agent-skills` 已推送 `v0.1.0`（`795192ea`）；`tools/ensure-agent-skills.ps1 -Action Ensure -RepoDir <临时兄弟目录>` 首次 `action=cloned`/`commit=795192ea`，二次 `action=current`、`dirty=false`；从该 checkout `default-skills.ps1 -Action Import --offline --skip-vbuilder` 将 commit `795192ea` 写入工程 `skills-lock.json`，`be skill verify` 6/6 通过。update/check 的增量与冲突保护由模块 `tools/test-skills.ps1`（36 断言）与 `tools/test-agent-skills.ps1`（13 断言）覆盖。
- [ ] 桌面 Full 实际构建/安装后从内置快照导入并启动验证（未打包安装，保持未勾选）。
