## 1. Core

- [x] 1.1 Add `src/render/PerformanceProfile.wang` with four tiers, presets, validation, device scoring/recommendation and bounded overrides.
- [x] 1.2 Add `docs/performance-tiers.md` with preset table, scoring formula, override keys/ranges and boundaries.

## 2. Verification

- [x] 2.1 `tests/PerformanceProfile.test.wang` 4/4 VM and 4/4 native on macOS Apple M4 (2026-12-25); strict ownership passes.
- [x] 2.2 Four preset/override/VSM fields covered, including invalid combination rollback and 4K tier adjustment.

## 3. Follow-ups

- [x] 3.1 Wire tier settings into native Player (`PlayerSetQuality*`, render-scale target/upsample, shadow flag sync) and Web player (`data-quality` canvas render scale); tests/PlayerQuality VM+native 1/1. GI, particles, physics and Editor live settings still open.
- [ ] 3.2 Wire GI/particles/physics/Editor settings hot update and full VSM GPU page atlas.
- [ ] 3.3 Add host benchmark input, device capability probing and named custom tier registry/UI.
