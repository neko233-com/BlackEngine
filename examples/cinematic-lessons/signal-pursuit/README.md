# Signal Pursuit

Runway rails and the survey drone’s amber tail light establish the direction of travel. The opening chase camera places the drone in the environment. A 520 ms blend beginning at 3.08 seconds takes the viewer into the pursuer’s point of view while the light stays ahead. A small counterclockwise bank makes the first-person turn feel more unstable. The hard cut at 6.6 seconds reveals the floodgate; the vertical shot at 7.9 seconds gives the viewer a clear read of the exit route.

- Compare **2100 ms** for the chase view, **4700 ms** for the banked first-person shot, **7400 ms** for the gate, and **8300 ms** for the overhead composition.
- Scrub backward over the blend. The drone translates from authored scene keys, so returning to the same timestamp restores its exact position.

[Timeline](main.cinematic.json) · [Procedural scene](main.film-scene.json)

## Interactive performance

[Director sidecar](main.director.json) uses the same timeline. The squad first waits for a decision. `intercept` starts the chase once the gameplay fact `target_visible` is 1. `observe` skips to the gate view. Both branches end with a cue that hands control back to the game.

```powershell
pwsh -NoProfile -File ./tools/be.ps1 cinematic story examples/cinematic-lessons/signal-pursuit/main.cinematic.json intercept 420 target_visible=1 actor_x_mm=800
pwsh -NoProfile -File ./tools/be.ps1 cinematic story examples/cinematic-lessons/signal-pursuit/main.cinematic.json observe 420
```
