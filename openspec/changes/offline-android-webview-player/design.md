## Design

`tools/player.ps1 android -Project` stages project inputs and invokes the existing Web project packager. The resulting Web assets are copied into the APK under `assets/site/`; the Java activity opens the local asset origin and rejects requests outside it. The manifest omits `INTERNET`.

The Web gameplay adapter checks Wang Wasm ABI v2, loads the Wang bundle once into the current WebAssembly instance, calls `wang_run_loaded` for subsequent frames, and calls `wang_unload` when the project session ends. ABI mismatch is an explicit error. The previous one-shot `wang_run_bundle` API is not used as a frame loop.

macOS `-VerifyInstall` resolves the configured BlueStacks Air instance, checks packaged assets and permission state, installs and launches the APK, requires a logged rendered frame, checks process survival, samples a screenshot, and writes `verification/report.json`. When the project has the player-position HUD, it also sends Android Back and a resume tap and records both results. Without that HUD, it reports pause/resume as not tested and retains normal Android activity-close behavior. This verifies the Android WebView shell and basic lifecycle; it does not claim complete gameplay coverage or Android hardware WebGPU support.

The Android project target currently emits a debug-signed APK. `-AppBundle`, custom keystore, and alias requests are rejected until a release signing and AAB path is implemented.
