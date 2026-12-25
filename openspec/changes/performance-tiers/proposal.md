## Why

Games need one native quality vocabulary across hardware capabilities, user presets and project overrides. Low/Medium/High/Ultra, deterministic device scoring and bounded overrides should be part of the engine rather than reimplemented per game.

## What Changes

- Add `src/render/PerformanceProfile.wang`: four stable tier ids/names/labels, validated presets including VSM/GI/LOD/visibility/particle/post fields, deterministic 0..1000 device score and recommendation.
- Add bounded key/value overrides with transactional `ApplyOverrides` and `Resolve`.
- Document tier values, scoring formula, override ranges and current integration boundary.
- Reserve VSM fields and link to the VirtualShadowMap planner.

## Capabilities

### New Capabilities

- `performance-tiers` defines tier presets, device scoring, recommendation and override behavior.

## Impact

The module is pure Wang and does not itself change renderer, physics or player settings. Presets and overrides are ready for host integration; actual renderer/player wiring remains a follow-up.
