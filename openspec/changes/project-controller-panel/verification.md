# Controller panel verification — Windows x64

Reproduction: [gamepad authoring](../../../docs/gamepad.md). Evidence below is local to the workstation under Editor `build/`, not checked in. These are separate layers; input vectors and GPU readbacks are not counted as additional end-to-end cases.

- `pad-suite-d052174f1b614ae4a5fc1065d3493969`: 329 tests in the interpreter, same 329 native, no skips or unsupported files. Includes 8 codec and 9 editor tests. Both storage modes exercised 29 filesystem probes each (`pad-storage-00f97694f7a543a9a827e2251c6cd131`).
- `debug-check-bee6189e3a2e4592822069da91ecc2eb`: settings, toolbar, toolbar_groups, inspector-search, particles, active_ui, browser, layout_ui, verify-authoring and verify-identity passed serially. `debug-check-9695e728c4254bcea26e37b10ad0c826`: reran both native HWND projects and settings after final label and non-key event adjustments. Both produced the same mapping digest as the exports below.
- `pad-release-20fc48b5b5384c61a7d37fd43171bcc7`: built 0.1.0 MSI (SHA256 c421a190d8c8b337e379a0655feb6683e37f4b0098271ffae248fb17e6034137). Cabinet checked, native binary reproduced from package sources, project toolbar opt-in checked. No installation over the running Editor.

## From editor saves to players

Each project saved only format, south=0, east=64 and rt=18, SHA256 F94B39CCD614757C1505538BD04EA0A24DB7BE481A03474A56E103FB8FDB67E5. See pad-players.json, windows-verified.json, installed-windows.log and mumu/report.json in the following directories. The project graph was required to bind assets/main.scene; no CLI scene override. Each project's BE2 payload matched across the four exports and its installed Windows player.

| Project | Directory | D3D12 synthetic input checks | Windows installed readbacks | Hardware WebGPU checkpoints |
| --- | --- | ---: | ---: | ---: |
| 3D | pad-ui-bbed59d60737466db8c31ae4b117e030 | 30 | 75 | 12 |
| 2D | pad-ui-b608c9b9059a4328aa16d7e49df9d757 | 27 | 60 | 9 |

Each Android APK passed DEX checks and 8 JVM checks before actual installation on MuMu 0 (Android 15 x86_64, GLES 3.2). Installed APK digests matched. ADB gamepad events: 3D East scored 1, RT moved and changed camera in the same press, release cleared buttons (mumu/pad-events.log). In 2D gameplay level 2 paused for upgrade; South left the card selection intact, East resumed at tick 1604 (mumu/gamepad-report.json). Both temporary APKs and both Windows QA players removed after checks.

Windows XInput and browser gamepad reports were simulated; no physical controller, Android phone or Apple hardware tested. iOS checks cover generated Swift bindings and dependencies only, not compilation or execution. Mapping changes require a player rebuild.
