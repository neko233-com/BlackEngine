# Android WebView Player

`tools/player.ps1 android -Project <path>` builds the project's Wang gameplay into a local Web package, then packages those exact files in an offline Android WebView APK. The activity blocks requests outside its packaged asset origin; the APK manifest does not request `INTERNET`. The Web renderer tries WebGPU and falls back to WebGL2.

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./build/my-game -OutDir ./build/android/my-game -VerifyInstall
```

On macOS, `-VerifyInstall` installs and exercises the APK in BlueStacks Air. The check confirms a rendered frame, process survival, APK contents, package identity and a nonblank screenshot. When the project enables `hud: "player-position"`, it also checks Android Back pause and touch resume; without that HUD, Back keeps Android's normal activity-close behavior. Its report and screenshot are written under `verification/` in `-OutDir`.

Local FlyPet validation used BlueStacks Air instance `Baklava64_u1` (Android 16). The HUD-enabled APK rendered through WebGL2, passed Back/pause/resume, and recorded 14,400 nonblack screenshot samples; its SHA-256 was `c54abb15d3771d3179243d45632893d09025dcbfc813b704eb6cd60c26e147fd`. A separate no-HUD APK passed launch/frame checks and reported `pauseResumeTested: false`.

The WebView APK is signed with a stable per-user local debug key under the BlackEngine Player data directory. The current `tools/player.ps1 android` path does not support a custom release keystore or AAB output. This path is for local development and emulator validation; the engine's previous native GLES APK validation remains documented in [android-player.md](android-player.md), but it is not the path selected by `tools/player.ps1 android`.

The BlackEngine Web gameplay bridge requires Wang Wasm ABI v2. It loads the project bundle once per WebAssembly instance and retains the Wang VM between frames. The Web game package and the Android activity do not fetch executable code or project assets at runtime.
