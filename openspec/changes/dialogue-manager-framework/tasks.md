## 1. Package skeleton

- [x] 1.1 Add `packages/BlackEngine-DialogueManager/wang.toml` with name `BlackEngine-DialogueManager`, version `0.1.0`, `entry = "src/Lib.wang"`, optional framework description and empty `[dependencies]`.
- [x] 1.2 Add `src/Lib.wang` with `@Version("1")`, no top-level `var`, and clean `wang check --ownership`.

## 2. Runtime

- [x] 2.1 Implement `blackengine.dialogue/1` parser, validator and canonical `EncodeScript` round-trip.
- [x] 2.2 Implement `Manager` lifecycle, deterministic `Step`, `Advance`, `Choose`, `CompleteTyping`, `SetAuto`, `SetLocale`, `SpeakerName`, `VisibleText`, `CurrentLine`, `VisibleChoices`, `CurrentChoicesCount`, state queries, vars/flags/seen, `EvalCondition`, `DrainEvents`, `DrainCommands`, `Snapshot`, `Restore`, `State`, `LastError`.
- [x] 2.3 Implement optional `src/StoryBridge.wang` with `FromStoryMarkdown`, `StartStory`, `ToDialogBox`.

## 3. Verification

- [x] 3.1 Add `tests/Lib.test.wang` (11 `@Test`) and `tests/StoryBridge.test.wang` (4 `@Test`).
- [x] 3.2 Add `tools/test-dialogue-manager.ps1` gate with ownership, VM and native counts and one-line JSON summary.
- [x] 3.3 Run gate on macOS: 0 owned ownership violations, VM 15/15, native 15/15, 0 unsupported; 184 upstream ownership violations recorded separately.

## 4. Documentation

- [x] 4.1 Add `README.md`, `README-CN.md`, `docs/dialogue-manager.md`, and this OpenSpec change.
- [x] 4.2 Validate `openspec validate dialogue-manager-framework --strict --no-interactive`.
