## Why
Preserve Android player diagnostics beyond logcat without exposing user or feed data, blocking rendering or growing storage indefinitely.

## What Changes
- Add a bounded private rolling sink fed by safe player events.
- Exercise date and exact size boundaries on a desktop JVM and a MuMu-installed test APK.

## Capabilities
### New Capabilities
- `android-private-logs`: bounded private player diagnostics.

## Impact
Android player and its packaging tests only. No engine API, update protocol or logging service.
