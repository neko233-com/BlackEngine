# BlackEngine-SharedCore

English | [简体中文](README-CN.md)

Deterministic, dependency-free shared foundation for BlackEngine, all platform modules and gameplay demos. Pure Wang, integer-only, safe for Hybrid AOT/WangLib hot updates and lockstep replay.

## Features

- **Math**: `Clamp`, `LerpInt`, `Approach`, `WrapInt`
- **Deterministic RNG**: Park-Miller `NewRng`, `NextInt`, `NextRange`, `NextPermille`, `StateOf`, `RestoreRng` (state save/restore for replay)
- **Fixed-step clock**: `NewClock`, `AdvanceMs` with accumulator, spiral-of-death guard and `DroppedMs`, `AlphaPermille`
- **Input edges**: `InputMap` with `SetAction`, `Pressed`, `Held`, `Released`, `EndInputFrame` shared by touch/keyboard/gamepad backends
- **Event bus**: `On`, `Off`, `Emit`, `Drain` with deterministic FIFO delivery limited to subscribed topics
- **Versioned save envelope**: `SealEnvelope`, `VerifyEnvelope`, `EnvelopeVersion`, `EnvelopePayload` (`BESC1|version|len|sha256|payload`)

## Test

```bash
wang test tests/SharedCore.test.wang
wang test --native tests/SharedCore.test.wang
```

Current result: 6/6 tests pass in VM and native modes.

## Use

Vendored into BlackEngine at `packages/shared-core` and wired into all 8 platform modules as a shared capability.
