# BlackEngine-template-FPS

A pure Wang tactical extraction shooter demo inspired by the mission rhythm of modern military FPS games such as Delta Force: enter, engage, secure intelligence, and reach extraction. `src/Fps.wang` provides fixed tick gameplay state; `window/` connects a desktop window, keyboard and mouse input, a procedural first person scene, and a tactical minimap. The scene uses geometry and needs no extra art pack.

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode play
```

Controls: WASD move and strafe, Q/E turn, Tab toggles aim, Shift sprints (K toggles), left click or Space fires, R reloads, F interacts, and Esc quits. Clear the guard, secure the intel, then reach and activate extraction. The system language selects Simplified Chinese, Traditional Chinese, or English.

Gameplay API: `New()` creates a mission state, `state.Step(input)` advances one simulation tick, and `Demo()` replays the extraction. `tests/Fps.test.wang` covers hitscan, armor, sprint, collision, reload, objective gating, and deterministic replay.

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode verify
pwsh -NoProfile -File ./run.ps1 -Mode smoke
```

`verify` runs FPS, SLG, and simulation management gameplay suites on both VM and native backends, then compiles the window entry. `smoke` opens a Full HD window and saves a screenshot. `wang-gui v0.4.0` is pinned in `window/wang.lock`.
