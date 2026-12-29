# BlackEngine-DialogueManager

**English** | [中文](README-CN.md)

Optional, dependency-free dialogue presentation and story branching framework for BlackEngine games. Pure Wang, deterministic fixed-step state machine, no engine core or template changes required.

Add it only to games that need a dialogue manager. `src/Lib.wang` has **zero git/path dependencies** and is not imported by the engine core, default templates, or players.

## Features

- `blackengine.dialogue/1` JSON script format with canonical round-trip encoding and validation.
- Deterministic typewriter (`Step(mgr, dt_seconds)`), auto-advance delay, complete/skip, advance, conditional choices.
- Variables, flags, seen-line tracking, condition expressions (`flag:key`, `!flag:key`, `var:key=value`, `seen:line`, `trust>=5`, `&&`, `||`).
- Locale-keyed speaker aliases from script `vars` (`speaker.<key>` with `en=...|zh=...` or `speaker.<key>.<locale>`).
- Typed event queue (`line_start`, `typing_complete`, `choice`, `action`, `end`) and drained action command strings.
- JSON `Snapshot` / `Restore` for save integration.
- Optional `src/StoryBridge.wang` converts Story233 Markdown to scripts and to the existing `blackengine-dialog` `Box`.

## Optional dependency in a game `wang.toml`

```toml
[dependencies]
dm = { path = "../../packages/BlackEngine-DialogueManager" }
```

When consuming a tagged release, replace `path` with the published Git tag dependency. Do **not** add this dependency to `src/wang.toml`, templates, or player builds.

## Script format (`blackengine.dialogue/1`)

```json
{
  "format": "blackengine.dialogue/1",
  "id": "intro",
  "start": "l1",
  "vars": {
    "trust": "0",
    "speaker.nek": "en=Neko|zh=猫"
  },
  "lines": [
    {
      "id": "l1",
      "speaker": "nek",
      "text": "Hello traveler",
      "portrait": "nek_smile",
      "emotion": "happy",
      "voice": "v_intro",
      "next": "l2",
      "speed": 30,
      "choices": []
    },
    {
      "id": "l2",
      "speaker": "nek",
      "text": "Choose a path",
      "choices": [
        {
          "text": "Take the key",
          "next": "l3",
          "condition": "trust>=5 && !flag:locked",
          "record": "r_key",
          "action": "give:key"
        }
      ]
    },
    { "id": "l3", "speaker": "nek", "text": "Welcome", "choices": [] }
  ]
}
```

Validation enforces: exact `format`, non-empty `id`/`start`, unique line ids, non-empty line and choice text, valid `next` and choice `next` references, and 0..8 choices per line. `EncodeScript` emits canonical JSON with sorted `vars` keys.

## API overview

```wang
import dm;
@Version("1")

pub fn Example(scriptText: string) {
    const mgr = dm.New(scriptText);
    if (dm.LastError(mgr) != "") { return; }
    dm.SetLocale(mgr, "zh");
    dm.Start(mgr, "");
    dm.Step(mgr, 0.25);              // typewriter using dt_seconds, no wall clock or RNG
    const shown: string = dm.VisibleText(mgr);
    const speaker: string = dm.SpeakerName(mgr, dm.CurrentLine(mgr).Speaker);
    dm.CompleteTyping(mgr);
    if (dm.CurrentChoicesCount(mgr) > 0) {
        dm.Choose(mgr, 0);
    } else {
        dm.Advance(mgr);
    }
    const events = dm.DrainEvents(mgr);
    const commands: List<string> = dm.DrainCommands(mgr);
    const save: string = dm.Snapshot(mgr);
    dm.Restore(mgr, save);
}
```

State constants: `STATE_IDLE`, `STATE_TYPING`, `STATE_WAIT`, `STATE_CHOICE`, `STATE_ENDED`. State queries: `State`, `IsActive`, `IsTyping`, `IsWaiting`, `IsChoosing`, `IsEnded`, `LastError`. Data setters/getters: `SetVar`, `GetVar`, `SetFlag`, `GetFlag`, `HasSeen`, `RecordSeen`, `EvalCondition`, `SetAuto`, `SetAutoDelay`, `SetSpeed`, `SetLocale`. Script entry points: `ParseScript`, `EncodeScript`, `Validate`, `LoadScript`.

Optional bridge (`src/StoryBridge.wang`, not imported by `Lib.wang`):

- `FromStoryMarkdown(markdown) -> Script`
- `StartStory(mgr, markdown) -> bool`
- `ToDialogBox(script, start_id) -> dialog.Box`

## Verification

Run from the BlackEngine repo root with the current Wang release compiler:

```powershell
pwsh -NoProfile -File ./tools/test-dialogue-manager.ps1
```

Latest headless evidence (macOS, `../wang/target/release/wang`): strict ownership 4/4 owned files clean (0 owned violations; 184 upstream violations in imported `blackengine-story` and `blackengine-dialog` recorded separately), VM 15 passed / 0 failed (`Lib.test.wang` 11, `StoryBridge.test.wang` 4), native 15 passed / 0 failed / 0 unsupported.

A later targeted check on Wang Release `D8DD0DF14D20` passed snapshot restore and ended-state cases in VM and native. A separate game imported the package through a local manifest dependency and produced the same branch, event order and single command in VM and native AOT. It also confirmed that a malformed snapshot leaves the current state and queued command intact.
