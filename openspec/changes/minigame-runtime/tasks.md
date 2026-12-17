## 1. Runtime
- [x] 1.1 Add the frame, input, lifecycle and local audio adapter.
- [x] 1.2 Render the ordered atlas batch and fit the display rectangle.

## 2. Evidence
- [x] 2.1 Exercise errors, lifecycle and controls under a simulated platform.
- [x] 2.2 Run exported WeChat and Douyin packages with actual compiled Wang gameplay.
- [x] 2.3 Check offscreen WebGL pixels and validate OpenSpec.
- [ ] 2.4 Verify each platform in its official IDE and on a real device.

## Evidence (2026-12-13)
Node 26.13.1: six host tests passed. Packages under `build/mini-games/a0b3082c9c864082956a1795c011071e`; logs in `build/minigame-verify-634205efc09441028988aa40e6daad6e`. Each package loaded its own compiled Wang gameplay under a simulated platform host. Each requested cue 2 on reset. Headless Edge replayed the two captured batches per package with its packaged WebGL renderer and atlas using Playwright Core 1.58.2.

| Package | Simulation steps on drag | Player X: initial → drag → resume → reset | Sprites | WebGL readback hashes |
| --- | ---: | --- | --- | --- |
| WeChat landscape, day | 8 | 64 → 70.1333 → 70.1333 → 64 | 117 → 117 | 1974302746 → 740195123 |
| Douyin portrait, night | 16 | 64 → 76.2667 → 76.2667 → 64 | 124 → 137 | 3461091473 → 1363760061 |

This does not establish audible device playback, device performance or platform certification. See `minigame/tests/README.md` for commands and remaining device checks.
