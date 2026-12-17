# BlackEngine Demo2D

Standalone pure-Wang **Vampire-Survivors-style cel/anime roguelike** demo for
offline / Android-APK visual acceptance. No MuMu / adb on this machine:
**emulator run 未验证**. All evidence below is offline software-raster PNG plus
deterministic `frame_hash`.

## Why standalone

Its own Git repository, consumed as a demo, not a module inside BlackEngine.
`wang.toml` declares no dependency: BlackEngine's `package.entry` is a hub
executable with no public library surface. The demo carries its own software
framebuffer, toon renderer, and stored-DEFLATE PNG writer. No Vulkan FFI, no
wall clock, no random source.

## Run

```powershell
$w = "$env:USERPROFILE\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\main.wang
& $w run src\main.wang
& $w test tests\demo_2d.test.wang -j 1
& $w test tests\demo_2d.test.wang -j 1 --native
```

`run` / `test` produce three deterministic frames in `build/shots/`:

- `demo2d-start.png` — initial state, no enemies, score 0
- `demo2d-mid.png` — combat: enemy crowd, bullet spread, XP gems
- `demo2d-end.png` — level-up or death settlement

## Gameplay contract

- Top-down arena, 30x18 tiles (8 px), viewport 160x90, camera clamps/follows.
- `Step(state, input, dt)` is pure; `time` comes only from accumulated `dt`;
  RNG is an explicit LCG seed inside the state. No wall clock, no global random.
- Auto attack fires at the nearest enemy; bullets, orbiting orbs, lifesteal and
  attack speed come from three-choose-one upgrades (`ChooseUpgrade(id)`).
- Enemies spawn in waves from the seed, chase the player, and deal contact
  damage; hp / shield / death / `Restart(seed)` are all deterministic.
- Gems grant XP; levelling pauses the sim into status `upgrade` with three
  explicit option ids.
- `RunDemo(verbose)` returns `VSReport { frames, score, kills, level, time,
  hash_stable }`; `hash_stable` compares three frame hashes across two
  independent replays.

## Anime rendering

`src/anime.wang` is a pure renderer: `(AnimeScene, AnimePalette) -> AnimeFrame`.
No `fs`, no clock, no RNG, no global mutable state. It provides 3-4 tone cel
shading, outline dilation (`AnimeOutline`), Q-chibi sprites with faces, sky
gradient + parallax, particles / speed lines, a pixel-font HUD, and two
palettes (`HOT` / `DAY`). `AnimePngEncode` returns bytes as a pure list.

## APK / wasm note

The simulation and renderer are pure Wang over integer lists and never link
platform graphics FFI. An Android-host action bridge can feed `InputState` into
`Step` and blit `AnimeRenderScene`'s framebuffer. **Do not call `RunDemo` or
`save_png` on-device** — PNG file IO is proof-layer only (`fs.write_bytes` in
`main.wang`, tests re-read files). Actual APK packaging / adb / MuMu validation
is [blocked] not installed on this machine.

## Verified here

`wang check src\main.wang` green; interpreter `wang test ... -j 1` 6/6 green;
native `wang test ... -j 1 --native` 6/6 green. Demo run prints
`score=146 kills=9 level=2 status=upgrade hash_stable=true`; all three PNGs pass
signature + non-black + tone-level + outline checks. No MuMu / adb run:
**未验证**.