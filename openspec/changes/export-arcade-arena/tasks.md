## 1. Export
- [x] 1.1 Integrate reviewed sources, HUD, effects and documentation.
- [x] 1.2 Exercise default and arcade exports, choices, damage and GPU rendering.

## Verification · Windows x64

- `pwsh -NoProfile -File tools/test-damage-game.ps1 -WindowsPlayer`: 15 interpreter / 15 native, first kill and digit fade.
- Same command with `-Arcade`: 22 interpreter / 22 native. The initial regression compared an absolute score to the kill bonus; fixed to assert a 10-point delta from the gem and draft baseline. Full rerun passed.
- WGL hidden player: 19 release readbacks and 44 additional arcade snapshots, first draft at tick 2057 with IDs 7, 8, 9. Slot 1 resumed at 2058. Separate hidden --verify replays for keys 2 and 3 captured 45 frames each, including Echo on both legs and Bloom at tick 18. Both variants produced EXE and MSI. No install, remote publication or gitlink change.
