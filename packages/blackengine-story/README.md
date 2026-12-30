# BlackEngine-Story

**English** | [中文](README-CN.md)

Engine story script runtime for BlackEngine with a Story233-compatible Markdown DSL: H1 title, global config, `##` nodes with `id`, metadata fields, speaker/text, options with conditions and record ids, typed commands, and runtime nodes for dialog, choice, end, delay, background, and video.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for resource validation.

## Features

- `Parse(markdown) -> Story` with error collection (`bad_option` etc.)
- Node types `dialog`, `choice`, `end`, `delay`, `background`, `video`
- Markdown fields `nextId`, `nextStoryId`, `condition`, `comment`, and global config lookup via `ConfigOf`
- Options `- text -> target [| condition] [| recordId]`
- Commands `- type: key=value, ...` with `FindCommand` and `CommandParam`
- `Runner` runtime: `Start`, `StartStory`, `Advance`, `Choose`, `Update`, `VisibleChoices`, `EvalCondition`, `DrainCommands`, `DrainEvents`
- Conditions: `hasItem:<id>`, variable comparisons (`trust>=5`, `==`, `!=`, `<`, `<=`, `>`)
- `Listener`: `OnNodeEnter`, `OnStoryCommand`, `OnStoryChoice`, `OnStoryEnd`

## Directory Layout

```
BlackEngine-Story/
├── wang.toml
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # resource validation (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
└── tests/
    ├── Story.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (load from here in tests)
```

## API Overview

- `Parse`, `NodeById`, `ConfigOf`, `FindCommand`, `CommandParam`, `ParseFloat`
- `NewRunner`, `AddListener`, `SetVar`, `GetVar`, `EvalCondition`, `VisibleChoices`
- `Start`, `StartStory`, `Advance`, `Choose`, `Update`, `HasRecord`, `DrainCommands`, `DrainEvents`

See `src/Lib.wang` for full signatures and class fields.

## Resources

`src/resources/manifest.json` and `src/resources/default-story.md`. Test fixtures are separate in `tests/resources/sample-story.md`.

## Build and Test

```bash
# run VM tests
wang test tests/Story.test.wang
wang test tests/Resources.test.wang
wang test tests/Fixture.test.wang

# run native tests
wang test --native tests/Story.test.wang
wang test --native tests/Resources.test.wang
wang test --native tests/Fixture.test.wang
```

Requires the Wang CLI (`wang`) and dependency fetching for `https://github.com/neko233-com/wang-json` (tag `v0.1.0`).

## License

See `LICENSE`.

## Scoped canonical qualification

Official Wang1.0.11 Mac ARM64 CWANG=0 strict ownership zero (45 functions/1 modules), exact original 6 cases each Source/WBC/native including resource fixtures; no skip/unsupported. Canonical `WangJson` alias with actual v3 immutable branch `773cb30ac82968053c8108b3193bffce6f522b84`, offline lock unchanged. Original resource JSON and test literals preserved. Aggregate four-package source receipt `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`. Independent exact named four-package graph actual strict266/8 and representative Source marker [run52841444734](https://github.com/neko233-com/BlackEngine/actions/runs/52841444734), shared selector `mono-narrative-locale-v0.1.0` exact same source, lock `cd68ffa2e87c3e0c0b17ae2ddab3094c21a7b5528c7e2a64f010c27a64347276`, qualification `8d230cc4f884eeabc5935b497b054c0e1ce638ee9c2913ede70f451cea344cd8`. [Scoped Story0.1.0 source](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-story-v0.1.0); same-source shared installed proof, no separate tagged runtime repeat or GUI/renderer/Full claim.
