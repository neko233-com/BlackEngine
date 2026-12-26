# Optional DialogueManager framework integration

`packages/BlackEngine-DialogueManager` is an **optional** gameplay framework package for individual games. It does not alter engine core, default templates, player builds, or the interface lock.

## Packaging boundary

| Layer | Contains | Does not contain |
|---|---|---|
| `src/Lib.wang` | `blackengine.dialogue/1` parser/encoder, validation, `Manager` state machine, events, commands, snapshots | Any git/path dependency, engine core imports, template wiring |
| `src/StoryBridge.wang` | Relative imports of `../../blackengine-story/src/Lib.wang`, `../../blackengine-dialog/src/Lib.wang`, `Lib.wang`; `FromStoryMarkdown`, `StartStory`, `ToDialogBox` | Imported by `Lib.wang` or engine builds |
| `tests/*.test.wang` | VM and native headless tests | Runtime assets in games |
| `wang.toml` | `name = "BlackEngine-DialogueManager"`, `version = "0.1.0"`, `entry = "src/Lib.wang"`, empty `[dependencies]` | Any dependency pin |

A game opts in through its own `wang.toml` dependency; the package is never a transitive dependency of `src/wang.toml`, `templates/sources/*`, or player exports. StoryBridge is opt-in by importing `StoryBridge.wang` directly; games that do not use Story233 or `blackengine-dialog` can compile `Lib.wang` alone.

## Host loop

Drive `Step(mgr, dt_seconds)` from the frame/render clock (presentation timing only); keep gameplay simulation on fixed tick and feed it `SetVar`, `SetFlag`, `Evaluate`, `Choose`, and `DrainCommands`. `Step` uses no wall clock or RNG, so the same dt sequence produces the same visible text and events.

1. `New(script_text)`; reject when `LastError(mgr) != ""`.
2. `SetLocale(mgr, locale)`; `Start(mgr, start_id)` (empty string uses `script.start`).
3. Each frame: `Step(mgr, dt_seconds)`; render `SpeakerName(mgr, CurrentLine(mgr).Speaker)` and `VisibleText(mgr)`.
4. On `IsChoosing`: render `VisibleChoices(mgr)` (conditions already applied) and call `Choose(mgr, index)`.
5. On `IsWaiting`/`IsTyping`: `Advance(mgr)` or `CompleteTyping(mgr)` for skip.
6. Every frame: `DrainEvents(mgr)` for audio/UI cues and `DrainCommands(mgr)` for gameplay commands.
7. For saves: `Snapshot(mgr)`; on load `Restore(mgr, snapshot)` (returns false on malformed data without mutating state).

## Localization

`SetLocale` does not alter gameplay state. `SpeakerName` resolves in order: `speaker.<key>.<locale>`, `speaker.<key>` (parsing `en=...|zh=...` or using the plain string), `<key>.<locale>`, then `<key>`. UI language selection may switch at any time and only affects displayed speaker names; line text itself comes from the script.

## Conditions and events

Condition grammar: `flag:key`, `!flag:key`, `record:key`, `seen:line`, `var:key=value`, bare truthy key/var, comparisons `>= <= == != > <` on vars, combined with `&&` and `||`. Choice `record` sets flag `record:<id>` and var `last_choice`; choice `action` is emitted as `EVENT_ACTION` and pushed to `DrainCommands`.

Event order for a choice: `line_start` (on entry), `typing_complete`, then on choose `choice`, `action`, `line_start` (next line) or `end`.

## Verification gate

```powershell
pwsh -NoProfile -File ./tools/test-dialogue-manager.ps1
```

Prints one-line JSON with ownership diagnostics (owned vs upstream), VM counts, and native counts. Upstream `blackengine-story` and `blackengine-dialog` currently report ownership violations when imported; the gate requires zero diagnostics in `packages/BlackEngine-DialogueManager/**` and records upstream counts separately.
