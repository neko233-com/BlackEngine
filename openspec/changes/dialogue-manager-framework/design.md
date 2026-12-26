## Context

`blackengine-dialog` owns the low-level dialog box presentation runtime and depends on `wjson`; `blackengine-story` parses Story233 Markdown. Both have upstream strict-ownership violations. A new optional package must stay dependency-free and strict-ownership clean on its own files while remaining able to bridge to those libraries from a separate module.

## Goals / Non-Goals

- Goals: pure Wang, zero dependencies in `Lib.wang`, deterministic `Step(mgr, dt_seconds)` with no wall clock or RNG, canonical script encoding, typed event/command queues, snapshot/restore, opt-in bridge.
- Non-Goals: changing engine core, templates, player builds, interface lock, upstream dialog/story packages, or rendering/widget implementation.

## Decisions

- Implement a small byte-oriented JSON reader/writer inside `Lib.wang` so `wang.toml` has an empty `[dependencies]` section and the package can be consumed with no transitive dependencies.
- Keep mutation inside class methods (`self`) and copy values when returning structs or lists so `wang check --ownership` is clean for all four owned Wang files.
- Normalize `EncodeScript` field order and sort `vars` keys for stable round-trip scripts and snapshots.
- Condition grammar supports `flag:key`, `!flag:key`, `record:key`, `seen:line`, `var:key=value`, numeric/string comparisons, `&&` and `||`. Choice records set `record:<id>` flag and `last_choice` var.
- `Step` advances typewriter at line `speed` or default `CharsPerSec`, then handles auto-advance delay only in `STATE_WAIT` with no visible choices. No wall clock or RNG is read.
- `StoryBridge.wang` imports `../../blackengine-story/src/Lib.wang`, `../../blackengine-dialog/src/Lib.wang`, and `Lib.wang` (paths resolved from `src/`). It is never imported by `Lib.wang`. `ToDialogBox` pushes all lines before wiring `next` and `choices` because `dialog.AddChoice` validates forward references.

## Risks / Trade-offs

- Importing upstream `blackengine-story` and `blackengine-dialog` pulls their existing ownership diagnostics into `wang check --ownership` on `StoryBridge.wang` and `StoryBridge.test.wang`. The test gate filters diagnostics by owned path, requires zero owned violations, and records upstream counts separately.
- Language UI text stays in game-owned locale vars or scripts; `SpeakerName` resolves locale aliases without changing gameplay state.
- JSON parser supports standard strings (including `\uXXXX`), numbers, booleans, null, arrays, and objects up to nesting depth 32; non-object roots and trailing data are rejected.
