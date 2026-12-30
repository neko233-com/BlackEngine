# Optional DialogueManager framework integration

`packages/BlackEngine-DialogueManager` is an **optional** gameplay framework package for individual games. It does not alter engine core, default templates, player builds, or the interface lock.

## Packaging boundary

| Layer | Contains | Does not contain |
|---|---|---|
| `src/Lib.wang` | `blackengine.dialogue/1` parser/encoder, validation, `Manager` state machine, events, commands, snapshots | Any git/path dependency, engine core imports, template wiring |
| `bridge/src/StoryBridge.wang` | Independent optional named package; exact Core, Story and Dialog dependencies; `FromStoryMarkdown`, `StartStory`, `ToDialogBox` | Imported by `Lib.wang` or engine builds |
| `tests/Lib.test.wang`, `bridge/tests/StoryBridge.test.wang` | Separate Source/WBC/native headless tests | Runtime assets in games |
| `wang.toml` | `name = "BlackEngine-DialogueManager"`, `version = "0.1.0"`, `entry = "src/Lib.wang"`, empty `[dependencies]` | Any dependency pin |

A game opts in through its own `wang.toml` dependency; the package is never a transitive dependency of `src/wang.toml`, `templates/sources/*`, or player exports. StoryBridge is opt-in via the independent [bridge package](../packages/BlackEngine-DialogueManager/bridge/README.md) with exact official v3 lock. Games that do not use Story233 or `blackengine-dialog` compile the dependency-free core alone.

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

Requires exact Wang1.0.11 and the already-installed bridge graph; emits one JSON summary of strict zero-diagnostic checks and exact Source/WBC/native counts for core11 and bridge4 separately. No upstream ownership waiver. Prior core and bridge candidate actual are distinct: [run52857372553](https://github.com/neko233-com/BlackEngine/actions/runs/52857372553) strict212/4 and original4×3 on exact named dependency graph. The dispatcher itself is not a new full executed regression claim; independent named branch-installed representative Source marker and strict213/5 passed [run52858824871](https://github.com/neko233-com/BlackEngine/actions/runs/52858824871); [StoryBridge0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/dialogue-story-bridge-v0.1.0) is the same qualified source ed34179e, not a separate tag runtime repeat.
