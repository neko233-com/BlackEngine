# BlackEngine-i18n

**English** | [中文](README-CN.md)

Engine localization runtime for BlackEngine: locale tables, fallback chains with cycle protection, active locale switching, key lookup and overrides, `{name}` placeholder formatting, missing-key events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- `New(active)` / `AddLocale(code, fallback)` / `SetActive` / `ActiveLocale`
- Fallback chain lookup with cycle protection and missing-key tracking
- `AddText` / `HasKey` / `Count` / `Translate` / `TranslateOr`
- `Format(key, argKeys, argValues)` for `{name}` placeholder substitution
- Missing-key events via `DrainEvents` and JSON loader `LoadConfig`
- Default resources under `src/resources/`, test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-i18n/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-i18n.json
└── tests/
    ├── I18n.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-i18n.json
```

## API Overview

- `New`, `AddLocale`, `SetActive`, `ActiveLocale`, `FindLocale`
- `AddText`, `HasKey`, `Count`, `Translate`, `TranslateOr`, `Format`
- `DrainEvents`, `LoadConfig(localization, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-i18n.json`; test fixture `tests/resources/sample-i18n.json`
- Tests: `I18n.test.wang` (2), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- Run from the library root:

```bash
wang test tests/I18n.test.wang
wang test --native tests/I18n.test.wang
```

## License

See `LICENSE`.

## Scoped canonical qualification

Official Wang1.0.11 Mac ARM64 CWANG=0 strict ownership zero (138 functions/4 modules), exact original 4 cases each Source/WBC/native including resource fixtures; no skip/unsupported. Canonical `WangJson` alias with actual v3 immutable branch `773cb30ac82968053c8108b3193bffce6f522b84`, offline lock unchanged. Original resource JSON and test literals preserved. Aggregate four-package source receipt `3c5e0a00ffe160fcf6c6291fcb4de42d76f2d0675d1ac37d9d8914be4809f484`. Independent exact named four-package graph actual strict266/8 and representative Source marker [run52841444734](https://github.com/neko233-com/BlackEngine/actions/runs/52841444734), shared selector `mono-narrative-locale-v0.1.0` exact same source, lock `cd68ffa2e87c3e0c0b17ae2ddab3094c21a7b5528c7e2a64f010c27a64347276`, qualification `8d230cc4f884eeabc5935b497b054c0e1ce638ee9c2913ede70f451cea344cd8`. [Scoped I18n0.1.0 source](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-i18n-v0.1.0); same-source shared installed proof, no separate tagged runtime repeat or GUI/renderer/Full claim.
