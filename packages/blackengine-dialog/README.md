# BlackEngine-Dialog

**English** | [中文](README-CN.md)

Engine dialog box runtime for BlackEngine: presentation state machine from typewriter to wait, conditional choices, and end. Includes auto-advance, skip/settle, backlog history, variable conditions, event queue, and lifecycle listeners.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for resource validation.

## Features

- States `STATE_IDLE`, `STATE_TYPING`, `STATE_WAIT`, `STATE_CHOICE`, `STATE_ENDED`
- Typewriter with configurable chars/sec (`SetSpeed`, per-line `SetLineSpeed`) and CJK-safe character slicing
- `PushLine`, `SetNext`, `AddChoice`, `ClearQueue` for graph-based dialog scripts
- Auto-advance (`SetAuto`) and skip/settle (`CompleteTyping`, `Settle`)
- Conditional choices evaluated against variables (`SetVar`, `EvalCondition`)
- Backlog history (`HistoryCount`, `HistoryAt`) and seen records (`HasRecord`)
- `Update(dt)` timer engine, `DrainEvents`, `Listener` callbacks

## Directory Layout

```
BlackEngine-Dialog/
├── wang.toml
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # resource validation (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
└── tests/
    ├── Dialog.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (load from here in tests)
```

## API Overview

- `New`, `Start(box, lineId)`, `Advance`, `CompleteTyping`, `Settle`, `Choose(box, visibleIndex)`
- `CurrentLine`, `VisibleText`, `CurrentChoices`, `IsActive`, `IsTyping`, `IsWaiting`, `IsChoosing`
- `PushLine`, `SetNext`, `AddChoice`, `SetVar`, `GetVar`, `EvalCondition`
- `Listener`: `OnLineStart`, `OnChar`, `OnLineComplete`, `OnChoice`, `OnEnd`

See `src/Lib.wang` for full signatures and class fields.

## Resources

`src/resources/manifest.json` and `src/resources/default-dialog.json`. Test fixtures live in `tests/resources/sample-dialog.json`.

## Build and Test

```bash
# run VM tests
wang test tests/Dialog.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# run native tests
wang test --native tests/Dialog.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

Requires the Wang CLI (`wang`) and dependency fetching for `https://github.com/neko233-com/wang-json` (tag `v0.1.0`).

## License

See `LICENSE`.

## Scoped canonical qualification

Official Wang1.0.11 Mac ARM64 CWANG=0 strict ownership zero (58 functions/1 modules), exact original 7 cases each Source/WBC/native including resource fixtures; no skip/unsupported. Canonical `WangJson` alias with actual v3 immutable branch `773cb30ac82968053c8108b3193bffce6f522b84`, offline lock unchanged. Original resource JSON and test literals preserved. Aggregate four-package source receipt `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`. Independent installed named package graph pending; no GUI/renderer/Full claim.
