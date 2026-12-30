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
- Optional independent [bridge package](bridge/README.md) converts Story233 Markdown to scripts and to the existing `blackengine-dialog` `Box`.

## Optional dependency in a game `wang.toml`

```toml
[dependencies]
GameDialogueManager = { git_package = { origin = "https://github.com/neko233-com/BlackEngine", tag = "dialogue-manager-core-v0.1.0", subdir = "packages/BlackEngine-DialogueManager" } }
```

The immutable source tag above selects the same already-qualified core Lib entry. Do **not** add this dependency to `src/wang.toml`, templates, or player builds.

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
import GameDialogueManager;
@Version("1")

pub fn Example(scriptText: string) {
    const mgr = GameDialogueManager.New(scriptText);
    if (GameDialogueManager.LastError(mgr) != "") { return; }
    GameDialogueManager.SetLocale(mgr, "zh");
    GameDialogueManager.Start(mgr, "");
    GameDialogueManager.Step(mgr, 0.25);              // typewriter using dt_seconds, no wall clock or RNG
    const shown: string = GameDialogueManager.VisibleText(mgr);
    const speaker: string = GameDialogueManager.SpeakerName(mgr, GameDialogueManager.CurrentLine(mgr).Speaker);
    GameDialogueManager.CompleteTyping(mgr);
    if (GameDialogueManager.CurrentChoicesCount(mgr) > 0) {
        GameDialogueManager.Choose(mgr, 0);
    } else {
        GameDialogueManager.Advance(mgr);
    }
    const events = GameDialogueManager.DrainEvents(mgr);
    const commands: List<string> = GameDialogueManager.DrainCommands(mgr);
    const save: string = GameDialogueManager.Snapshot(mgr);
    GameDialogueManager.Restore(mgr, save);
}
```

State constants: `STATE_IDLE`, `STATE_TYPING`, `STATE_WAIT`, `STATE_CHOICE`, `STATE_ENDED`. State queries: `State`, `IsActive`, `IsTyping`, `IsWaiting`, `IsChoosing`, `IsEnded`, `LastError`. Data setters/getters: `SetVar`, `GetVar`, `SetFlag`, `GetFlag`, `HasSeen`, `RecordSeen`, `EvalCondition`, `SetAuto`, `SetAutoDelay`, `SetSpeed`, `SetLocale`. Script entry points: `ParseScript`, `EncodeScript`, `Validate`, `LoadScript`.

Optional independent bridge (`bridge/src/StoryBridge.wang`, not imported by `Lib.wang`):

- `FromStoryMarkdown(markdown) -> Script`
- `StartStory(mgr, markdown) -> bool`
- `ToDialogBox(script, start_id) -> GameDialog.Box`

## Verification

Current strict combined dispatcher (the bridge's exact dependencies must already be installed):

```powershell
pwsh -NoProfile -File ./tools/test-dialogue-manager.ps1
```

Historical pre-1.0.11 headless evidence (macOS, `../wang/target/release/wang`): strict ownership 4/4 owned files clean (0 owned violations; 184 upstream violations in imported `blackengine-story` and `blackengine-dialog` recorded separately), VM 15 passed / 0 failed (`Lib.test.wang` 11, `StoryBridge.test.wang` 4), native 15 passed / 0 failed / 0 unsupported.

A later targeted check on Wang Release `D8DD0DF14D20` passed snapshot restore and ended-state cases in VM and native. A separate game imported the package through a local manifest dependency and produced the same branch, event order and single command in VM and native AOT. It also confirmed that a malformed snapshot leaves the current state and queued command intact.

## Current Wang1.0.11 core-only qualification

Official stock Wang1.0.11 CWANG=0 on Mac ARM64, strict100 functions/1 module, zero diagnostics. Original `Lib.test.wang` 11 each Source/WBC/native, no failures/skips/unsupported. Official semantic preview/apply only `dm`→`DialogueManager` in the core test (173 exact spans, checked164 calls and172 qualifiers); original business source, test bodies, protected strings/comments and resources remain unchanged. Actual receipt `e23e9e4895ecc2990d363de343a70b634a32e0512f549bcc4ac7bd5932c5ec3a`. Independent named branch-installed Lib actual [run52852111779](https://github.com/neko233-com/BlackEngine/actions/runs/52852111779), strict102/2 zero and representative Source marker, exact one v3 source generation lock05d7c2e9, receipt `f2047ee0e99bb820c93ce39049cb603ed6e83eb83667eb16fd1ccbe8ff82c5f8`. [Stable core-only source0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/dialogue-manager-core-v0.1.0) names identical qualified source51db1381; no separately executed tag-installed repeat. The former relative bridge and its four tests now have a sole independent owner under [bridge/](bridge/README.md). The exact alias-only relocation candidate passed original4×3 and strict212/4 with the official named Core/Story/Dialog/WangJson graph in [run52857372553](https://github.com/neko233-com/BlackEngine/actions/runs/52857372553); independent named branch-installed bridge actual [run52858824871](https://github.com/neko233-com/BlackEngine/actions/runs/52858824871), strict213/5 zero and exact representative Source marker, five-row v3 lock5a16e272. Stable [StoryBridge0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/dialogue-story-bridge-v0.1.0) selects identical source ed34179e; no separately repeated tag runtime. Historical old local/linked evidence above is not current qualification. No GUI/renderer/device claim.

Current scoped core commands, from this package root: `wang check . --ownership --json`; `wang test tests/Lib.test.wang --strict -j1 --result-json` (repeat selected mode with `--wbc` or `--native`). The optional bridge has its own explicit test file and lock. See [bridge/](bridge/README.md).
