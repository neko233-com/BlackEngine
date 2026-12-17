# Demo2D — deterministic cel/anime roguelike (Vampire-Survivors style)

## Scope

Standalone Git repo (`BlackEngine-Demo2D`). Pure Wang, software raster only.
Render core (`src/anime.wang`) has **no fs import**; PNG file IO lives only in
the proof runner and tests. No wall clock, no random source, no global mutable
state, no graphics FFI. Everything is a function of `(state, input, dt)` plus an
explicit seed carried inside the state.

## Gameplay contract

| item | value / rule |
|---|---|
| arena | 30 x 18 tiles, 8 px tiles, world 240 x 144 |
| viewport | 160 x 90 px, camera follows player and clamps to world |
| fixed clock | `dt = 1/60`; `time` is accumulated from `dt` only |
| movement | digital `InputState { up, down, left, right }`, 46 px/s, diagonal normalized |
| waves | spawn interval `70 - level*5` ticks (min 22); up to 3 per wave; cap 40 |
| RNG | explicit LCG seed in `GameState`; no global random, no wall clock |
| enemies | 3 kinds (normal / brute / bat), Manhattan-normalised chase, contact damage |
| auto attack | nearest target, 1..5 bullet spread, cooldown `36 - speed_lvl*6` ticks |
| weapons | orbiting orbs (integer 16-step cos/sin table), bullets, lifesteal, attack speed |
| drops | gems magnet toward player, grant XP; every 7th kill drops a heal/shield gem |
| level up | `xp >= xp_next` -> status `upgrade`, three explicit ids (1..6) from seed |
| upgrade | `ChooseUpgrade(state, id)` — explicit id + `if` chain (orbs / shots / lifesteal / speed / vitality / heal) |
| death / restart | hp <= 0 -> status `dead`; `Restart(seed)` rebuilds a fresh deterministic run |
| score | +10 per kill, +2 per gem, +50 per level; also reported: kills, level, survival time |

## Anime / cel rendering (`src/anime.wang`)

- **Q-chibi sprites**: player = radius-5 head + 6x4 body; enemies = radius-4 head + body.
  Each Q character gets face pixels (eyes + smile/frown) drawn after shading.
- **Cel shading**: `LEVELS = 4`; light ramp from a diagonal luminance, plus an
  upper-left highlight and lower-right shadow terminator. A 4-slot
  `AnimeToneTracker` records which tone levels were actually used (`levels` field).
- **Outline**: `AnimeOutline` does 4-neighbour edge detection and outward
  dilation into `outline` colour, counting `outline_pixels`.
- **Sky + parallax**: vertical sky gradient plus two camera-derived triangular
  ridges at different drift rates; far silhouettes are drawn above `HORIZON`.
- **Particles / speed lines**: positions from `hash_int(seed + frames*k)`, so
  they move deterministically with the tick counter and explicit seed.
- **Pixel font HUD**: 3x5 digits + HUD alphabet; HP / shield / XP bars,
  `LV`, `K`, `T`, `SCORE`, palette tag, and `LEVEL UP` / `GAME OVER` panels.
- **Two palettes**: `AnimePaletteHot` ("HOT", warm battle) and
  `AnimePaletteDaily` ("DAY", cool slice-of-life). Switching palette changes
  `frame_hash`.
- **API (PascalCase)**: `AnimeRenderScene`, `AnimePaletteHot`,
  `AnimePaletteDaily`, `AnimeOutline`, `AnimePngEncode`, `PackRgb`.

## Determinism / purity rules

- No top-level `var`; tunables are `let` constants. XOR/CRC tables are rebuilt
  per encode (AOT-safe, no global mutable List).
- `Step` deep-copies enemies, bullets, gems, choices and picks. `prev` is never
  mutated. Camera is derived from player position, not smoothed by wall time.
- Spawns, gem roll, upgrade options and particles all derive from the seed in
  state. Replaying the same seed + same bot input + same upgrade policy yields
  the same `frame_hash`.
- `frame_hash` is a deterministic polynomial over the RGB buffer mod a large
  prime; int64 wrap can print a negative value, still bit-stable.
- Physics here uses float64 positions/time because the task specifies dt
  accumulation. The BlackEngine main-repo fixed-point physics rule applies to
  the engine itself; this standalone demo keeps float64 and is validated by
  interpreter/native frame-hash equality instead.

## Three PNG proofs

`RunDemo(verbose)` writes three frames to `build/shots/` and returns
`VSReport`. Each `FrameProof` carries `hash`, `non_black`, tone `levels`,
`outline`, entity counts, status and `png_ok` (PNG signature read back).

- `demo2d-start.png` — initial state, no enemies, score 0.
- `demo2d-mid.png` — live combat: enemy crowd, bullets, XP gems.
- `demo2d-end.png` — upgrade (`status = upgrade`) or death settlement.

`hash_stable` replays the whole scripted timeline a second time with no IO and
compares all three hashes. Tests re-read each PNG and assert signature,
non-black pixels, 3-4 tone levels, outline pixels and palette name.

## Observed result (this machine, debug compiler)

```
demo2d score=146 kills=9 level=2 time=14.816666666666983 status=upgrade frames=889
start hash=-7507857253021007 non_black=43200 status=play  enemies=0 bullets=0 gems=0 levels=4 outline=48  palette=hot png_ok=true
mid   hash=-6963748892294167 non_black=43200 status=play  enemies=4 bullets=1 gems=4 levels=4 outline=137 palette=hot png_ok=true
end   hash=-1669406351414657 non_black=43200 status=upgrade enemies=5 bullets=0 gems=6 levels=4 outline=148 palette=hot png_ok=true
hash_stable=true
```

PNG files: 160x90 RGB8, stored DEFLATE, non-black = 43200/43200 pixels.

## Verification commands

From this repo root, with the absolute compiler path:

```powershell
$w = "$env:USERPROFILE\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\main.wang
& $w run src\main.wang
& $w test tests\demo_2d.test.wang -j 1
& $w test tests\demo_2d.test.wang -j 1 --native
```

## Boundaries

- APK / wasm: drive `Step` + `AnimeRenderScene` directly; use `AnimePngEncode`
  only when a byte blob is needed. **Do not call `RunDemo` / `save_png`** —
  those use `fs` and exist only for offline proof generation.
- PNG saving happens in `main.wang` proof layer and tests, never in `anime.wang`.
- No Android emulator / adb on this host: on-device and MuMu runs **未验证**.