## Context
Input is merged into 8 bits. A mapped action may have multiple physical aliases.

## Goals / Non-Goals
Allow per-project digital controls, independent analog hysteresis and button chords on gamepads only. Not raw analog delivery, a controller driver, or reconfiguration at runtime.

## Decisions
Optional flat UTF-8 JSON object gamepad.settings.json: required "format":"be.gamepad/1", optional case-sensitive integers 0..127 (0 unbound; OR combinations permitted). Exact 18-slot order and defaults:
left right up down south east west north lb rb lt rt ls rs aimLeft aimRight aimUp aimDown
1 2 4 8 64 0 16 32 16 32 0 0 0 0 0 0 0 0
First four map left stick AND D-pad. aim* = right stick. ls/rs = stick clicks. lt/rt = triggers. Axes/analog triggers engage at 0.35 and release at 0.25. Start+Select fixed at 128. No remapping of keyboard, touch or other sources. Preserve physical state before OR and compute pending actions from the resulting mask.
tools/player.ps1 passes optional [int[]]$GamepadMap to packers ONLY on explicit map; no file means no parameter. Use & "$PSScriptRoot/gamepad-map.ps1" -Map $GamepadMap to validate/normalize (null = defaults, returns one int[]). Emit only validated integer literals, never raw JSON. Reject conflicting maps for Android comparison. Same settings for editor previews and linked seats. Profiles shipped as constants; rebuild to change.

## Risks / Trade-offs
Bounds, duplicate keys, links and disabled actions require negative tests. Preserve press/release and hotplug behavior. Separate owners: Windows tools/windows; Android tools/android + pack-apk.wang.ps1; Web web + pack-web.ps1; integration tools/player.ps1, gamepad-map.ps1, iOS, docs and shared tests.
