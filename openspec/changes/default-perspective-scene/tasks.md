## 1. Initialization
- [x] 1.1 Select Natural perspective for editable 3D Scene only.
- [x] 1.2 Document initial projection and explicit toggles, update orthographic fixtures.

## 2. Verification
- [x] 2.1 Run strict OpenSpec and interpreter/native suites.
- [x] 2.2 Verify 3D startup, Reset, switching, reopen and Game isolation on Full HD.
- [x] 2.3 Verify the Demo2D atlas on Full HD.
- [x] 2.4 Exercise perspective, orthographic grid and authoring regressions.

## Local evidence (Windows x64, temporary projects, 2026-12-13)

- `wang check src/main.wang`: 82 modules. `wang test tests -j 6`: 489 passed; `--native`: 489 passed, 0 failed, 0 unsupported. Initial OpenSpec strict: 63 passed. Recheck all changes after concurrent Editor work.
- `pwsh -NoProfile -File tests/layout_ui.ps1 -SceneOnly`: 1920×1080 WGL, first Scene vs explicit Natural: 0 changed samples; Long vs Natural: 36,757. This probe does not test divider dragging.
- `tests/shot_ui.ps1`: 1920×1080, Reset in both modes, Game/Scene focus, keypad toggle, Game pixel isolation, picking, reopen and explicit Align passed.
- `tests/damage_ui.ps1 -TargetsOnly`: Demo2D 1920×1080 atlas controls present, no projection control. `tests/perspective.ps1`: near/far extents 140/62 px, clipping and picking passed. `tests/grid.ps1`: 3840×2054 orthographic grid passed.
- `verify-authoring.ps1`, `tests/move_ui.ps1`, `tests/multiselect.ps1` passed. Additional `tests/snapping_ui.ps1` and `tests/marquee_ui.ps1` require foreground activation of their own temporary window; last run blocked before drag capture, not counted as passing. No installed instance or user project was used.
