## ADDED Requirements

### Requirement: Dependency-free optional package

The `BlackEngine-DialogueManager` package SHALL be opt-in with `entry = "src/Lib.wang"`, version `0.1.0`, no git or path dependencies, and no imports from engine core, templates, or players.

#### Scenario: Core module ownership
- **WHEN** `wang check --ownership` runs on `src/Lib.wang`
- **THEN** it SHALL exit cleanly with zero ownership violations and no external dependencies

### Requirement: Script format and canonical encoding

The package SHALL parse and validate `blackengine.dialogue/1` JSON scripts containing `id`, `start`, `lines[]` (`id`, `speaker`, `text`, `portrait`, `emotion`, `voice`, `next`, `speed`, `choices[]` with `text`, `next`, `condition`, `record`, `action`) and optional `vars`.

#### Scenario: Round-trip
- **WHEN** a valid script is parsed with `ParseScript` and encoded with `EncodeScript`
- **THEN** re-parsing the canonical JSON SHALL produce the same script and the same encoded string, with `vars` keys sorted

#### Scenario: Invalid script rejection
- **WHEN** a script has a wrong format, duplicate line id, empty text, unknown `start` or `next` reference, empty choice text, or more than eight choices on a line
- **THEN** `Validate` SHALL return a non-empty error and `ParseScript` SHALL report `Ok = false`

### Requirement: Deterministic dialogue manager

`Manager` SHALL expose `New`, `Start`, `Step`, `Advance`, `Choose`, `CompleteTyping`, `SetAuto`, `SetLocale`, `SpeakerName`, `VisibleText`, `CurrentLine`, `VisibleChoices`, `CurrentChoicesCount`, `IsActive`, `IsTyping`, `IsWaiting`, `IsChoosing`, `IsEnded`, `SetVar`, `GetVar`, `SetFlag`, `GetFlag`, `HasSeen`, `RecordSeen`, `EvalCondition`, `DrainEvents`, `DrainCommands`, `Snapshot`, `Restore`, `State`, and `LastError`, and SHALL use no wall clock or random source.

#### Scenario: Fixed typewriter step
- **WHEN** two managers receive the same script and the same `Step(mgr, dt_seconds)` sequence
- **THEN** their state and `VisibleText` SHALL be identical

#### Scenario: Conditional choices and commands
- **WHEN** line choices have conditions such as `flag:key`, `!flag:key`, `var:key=value`, `seen:line`, and `trust>=5`
- **THEN** `VisibleChoices` and `CurrentChoicesCount` SHALL include only satisfied choices
- **AND** `Choose` on a visible index SHALL emit `choice`, emit `action` and enqueue the action string when present, and set the record flag

#### Scenario: Localized speaker alias
- **WHEN** `SetLocale(mgr, "zh")` is called and script `vars` contains `speaker.nek = "en=Neko|zh=猫"`
- **THEN** `SpeakerName(mgr, "nek")` SHALL return `猫` while gameplay state remains unchanged

#### Scenario: Snapshot and restore
- **WHEN** `Snapshot` is taken mid-dialogue and later `Restore` is called with that snapshot
- **THEN** state, visible text, vars, flags, seen lines, events and commands SHALL be restored
- **AND** a malformed snapshot SHALL return `false` without mutating the manager

### Requirement: Typed deterministic events

The manager SHALL emit events in a deterministic order with kinds `line_start`, `typing_complete`, `choice`, `action`, and `end`, and draining SHALL clear the corresponding queue.

#### Scenario: Drain ordering
- **WHEN** a line completes and a choice with an action is taken
- **THEN** `DrainEvents` SHALL report `choice` before `action` before the next line's `line_start`, and `DrainCommands` SHALL return the action string once

### Requirement: Optional Story233 and dialog bridge

`src/StoryBridge.wang` SHALL import `../../blackengine-story/src/Lib.wang` and `../../blackengine-dialog/src/Lib.wang`, SHALL NOT be imported by `Lib.wang`, and SHALL provide `FromStoryMarkdown`, `StartStory`, and `ToDialogBox`.

#### Scenario: Markdown mapping
- **WHEN** Story233 Markdown with dialog, choice, delay, background, and command nodes is converted
- **THEN** `FromStoryMarkdown` SHALL return a valid `Script` whose lines, choices, conditions, records and actions reflect the source nodes

#### Scenario: Dialog runtime conversion
- **WHEN** `ToDialogBox(script, start_id)` is called
- **THEN** the resulting `dialog.Box` SHALL contain all script lines with wired `next` links, choices, speed, and vars

### Requirement: Headless verification gate

`tools/test-dialogue-manager.ps1` SHALL run `wang check --ownership` on all four Wang files, VM and native test suites, verify exact passed/failed/unsupported counts, and print one-line JSON.

#### Scenario: Gate output
- **WHEN** the gate runs with the current Wang release compiler
- **THEN** it SHALL report zero owned ownership violations, zero VM failures, zero native failures, zero unsupported files, and record upstream ownership violations separately
