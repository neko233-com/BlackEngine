# BlackEngine-AudioMixer

**English** | [中文](README-CN.md)

Engine audio bus mixer for BlackEngine: parent hierarchy, integer 0..100 volume, mute and solo, cycle-safe reparenting, effective volume calculation, events, JSON config.

Part of the `BlackEngine-*` engine library family. Depends on `wang-json` (`WangJson`) for JSON parsing and resource validation.

## Features

- Bus definitions with parent, volume, muted and solo state (`AddBus`, `BusAt`, `BusCount`)
- `SetParent` validates parent existence and rejects cycles; `RemoveBus` rejects buses with children
- `SetVolume` validates 0..100; `SetMuted` / `SetSolo` / `AnySolo`
- `EffectiveVolume`: multiplies root-to-target bus volumes, returns 0 when any path bus is muted, and applies solo semantics (only buses ancestor-related to a solo bus are audible)
- Event log via `DrainEvents` and JSON loader `LoadConfig`
- Default resources under `src/resources/`, test fixtures under `tests/resources/`

## Directory Layout

```
BlackEngine-AudioMixer/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # runtime API (entry)
│   ├── Resources.wang    # manifest/config validators (WangJson)
│   └── resources/        # default resources shipped with the library
│       ├── manifest.json
│       └── default-mixer.json
└── tests/
    ├── AudioMixer.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # test-only fixtures (never shipped as defaults)
        └── sample-mixer.json
```

## API Overview

- `New`, `AddBus`, `FindBus`, `BusCount`, `BusAt`, `SetParent`, `RemoveBus`
- `SetVolume`, `SetMuted`, `SetSolo`, `AnySolo`, `EffectiveVolume`
- `DrainEvents`, `LoadConfig(mixer, json)`

## Resources and Testing

- Default resources: `src/resources/manifest.json`, `src/resources/default-mixer.json`; test fixture `tests/resources/sample-mixer.json`
- Tests: `AudioMixer.test.wang` (2), `Resources.test.wang` (1), `Fixture.test.wang` (1)
- Run from the library root:

```bash
wang test tests/AudioMixer.test.wang
wang test --native tests/AudioMixer.test.wang
```

## License

See `LICENSE`.


## Wang 1.0.11 canonical source qualification

Official stock Wang1.0.11 CWANG=0, Mac ARM64: strict 141/4 zero diagnostics and original 4 cases each Source/WBC/native, JSON resources and protected comments/literals unchanged. Official graph-only import planner refusal followed by exact bounded qualified alias migration; v3 WangJson773cb30a offline lock unchanged. Receipt `d33c49f8173d00bf717a3e2332a6c16bba57bde8fa42d1fff5925c739a2be0a9`. Independent named installed aggregate actual [run52846812202](https://github.com/neko233-com/BlackEngine/actions/runs/52846812202), strict172/6 and source marker, exact shared selector `mono-audio-combat-v0.1.0`, generated v3 lock59242dcd, qualification `5bb0f74fe18650b3158f014f5708434140f380c0570761b8c9911b356afabbc1`. [Stable source-only 0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-audiomixer-v0.1.0) tags the identical qualified source commit; no separate component-tag runtime rerun. Audio bus hierarchy, volume, mute/solo and JSON config model only; no audio device, PCM processing or codec.
