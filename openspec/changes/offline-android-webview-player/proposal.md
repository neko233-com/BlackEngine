## Why

The previous Android native project player path is retired. GPU gameplay projects still need a reproducible local APK path so the same Wang gameplay session used by the Web player can be checked on Android and BlueStacks Air.

## What Changes

- Add an explicit offline Android WebView player for `tools/player.ps1 android -Project <dir>`.
- Package the exact Web player files into the APK and block non-local WebView requests; the APK requests no `INTERNET` permission.
- Require Wang Wasm ABI v2 so project state survives repeated frame calls.
- Verify APK contents, first rendered frame, Android Back pause, touch resume, process survival, and screenshot on BlueStacks Air.
- Keep Android project output to a locally debug-signed APK for now; reject AAB and custom release signing requests instead of silently changing output.

## Capabilities

### New Capabilities
- `offline-android-webview-player`: build and locally verify offline Android APKs for GPU gameplay projects.

## Impact

- `tools/player.ps1`, `tools/pack-web.ps1`, `tools/android/pack-webview.ps1`, `tools/android/WebPlayerActivity.java`, and `tools/android/verify-bluestacks.ps1`.
- `web/compile-game.ps1`, `web/gameplay.mjs`, `web/game.mjs`, and Wang Wasm ABI v2.
- Android/Web player documentation and incremental tests.

This is an explicit Android runtime path, not an automatic fallback from another target. The retired native APK path remains separate.
