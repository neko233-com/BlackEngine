# wang-dialogue

English | [简体中文](README-CN.md)

Branching dialogue graph runner for Wang. Pure Wang, JSON validation reuses `wjson`.

## Features
- Nodes: `AddNode(runner, id, speaker, text, next, condition, action)` — unique non-empty ids, duplicate/empty rejected
- Choices: `AddChoice(runner, node_id, text, next, condition, action)` — non-empty text, target node must already exist (or empty next), unknown node rejected
- Variables and conditions: `SetVar`, `GetVar`, `EvalCondition` supporting empty condition, truthy flag (`1`/`true`), string `==` / `!=`, numeric `>=` `<=` `>` `<`
- Execution: `Start(runner, id)`, `Advance(runner)`, `CurrentChoices(runner)` (filtered by condition), `Choose(runner, index)`
- Diagnostics: `VisitCount(runner, id)`, `LogText(runner)` audit trail (`enter:<id>`, `action:<name>`), `LastError` (`unknown_node`, `condition_failed`), `Finished`
- Failed transition sets `Finished=true`, clears `Current`, preserves `LastError`; terminal nodes with no next/choices finish immediately

## Test
```bash
wang test tests/Dialogue.test.wang
wang test --native tests/Dialogue.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang
```

## Resources
- `src/resources/manifest.json`, `src/resources/default-story.json`; `src/Resources.wang`: `ManifestJson`, `ValidateManifest`, `ValidateStory`
- Test fixture: `tests/resources/sample-story.json`.
