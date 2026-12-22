## Why

The duel needs a repeatable test for fast input during hit stop. A deterministic hash establishes simulation behavior but cannot tell us when the player first submits a frame containing a new action.

## What Changes

- Test held movement, buffered attacks, dodge cancellation and counter timing in both Wang execution modes.
- Exercise a separate native test executable through the same input mapping, fixed-step combat and presentation as the player.
- Record ownership diagnostics against the actual entry graph and remove invalid writes without changing shared object identity.
- Reproduce shared-list reference semantics separately from the game and compare the deployed and isolated compilers.
- Alternate identical replays in one window, separating host draw time from present-call time without forcing synchronization.
- Exercise the standard player against a locked enemy and two pursuing flankers. Audit the damage pulse independently of the bounded frame sample.
- Attribute slow frames to measured CPU phases, compare one rendering candidate and replay controller transitions independently of the physical host.
- Exercise pause and recovery across native key windows and mapped controller reconnects in the same hit-stop replay.
- Locate host frame budget crossings in sustained, bounded HD encounters with configurable active enemies and optional reduced hit feedback.

## Capabilities

### New Capabilities

- `chrono-action-latency` measures synthetic input in the Chrono Arena example.

## Impact

Touches the example, the action map, fixed stepper and Demo3D sort. Existing public interfaces and GUI pin remain unchanged. No test event source ships in the game entry.
