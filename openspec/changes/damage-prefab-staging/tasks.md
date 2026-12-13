## 1. Implementation
- [x] 1.1 Validate and stage the isolated factory for player and gameplay-only builds.
- [x] 1.2 Include the effective factory in project and stage fingerprints.
- [x] 1.3 Add regression cases for boundaries, links, ancestry, script selection and isolated stages.
## 2. Verification
- [x] 2.1 Run test-stage-damage-prefab, reload and framework gates, and strict OpenSpec.
- [x] 2.2 Confirm the generated component in a project player alongside the sample project and Editor.

## Verification notes (Windows x64)

- Staging, schema and framework guards rejected 39, 48 and 25 invalid candidates respectively. Framework installer and native import passed. The 2D/3D project and isolated-copy tests passed in both backends.
- A disposable damage project passed the native snapshot probe (24 ticks, BES1 profile 2, 21143 bytes). A separate custom script ignoring its enabled argument received all three callbacks only when enabled, on interpreter and native.
- Those checks use headless probes, not a rendered Editor or player window.
- The Editor -Damage single-Game probe subsequently built and ran the sample, verified the native child, and matched 100128/100128 paused pixels on Windows x64. The GPU replay checked first kill and number motion.
