# BlackEngine-i18n

**English** | [中文](README-CN.md)

Engine localization runtime for BlackEngine: locale tables, fallback chains with cycle protection, active locale switching, key lookup and overrides, `{name}` placeholder formatting, missing-key events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`wjson`) for JSON parsing and resource validation.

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
│   ├── Resources.wang    # manifest/config validators (wjson)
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
