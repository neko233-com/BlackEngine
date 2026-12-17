## Context
Let gameplay projects rebind keys without changing the input ABI.
## Goals / Non-Goals
Compile a strict sparse keyboard mapping for Windows, WebGPU and Android. No remapping of touch, controllers or system shortcuts; iOS hardware keyboards are out of scope.
## Decisions
Windows lane owns tools/windows; browser lane owns web and tools/pack-web.ps1; engine lane owns tools/keyboard-map.ps1, Android, shared builds, reload and contracts.
keyboard.settings.json (regular exact-case UTF-8 up to 4096 bytes) be.keyboard/1: KeyA..KeyZ except KeyR, Digit0..9, Numpad0..9, ArrowLeft ArrowRight ArrowUp ArrowDown Space. Defaults WASD + arrows, Q/E/Space for 3D and 1/2/3 including numpad for 2D. R reserved. 50 masks passed as -KeyboardMap, 0..127. Hot code cannot change keyboard settings. Windows VK identifiers, web KeyboardEvent.code, Android keycodes.
## Risks / Trade-offs
Reject unsupported assets explicitly. No change to existing project files.
