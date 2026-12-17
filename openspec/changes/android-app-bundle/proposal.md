## Why
APK deployment does not test split delivery. Developers need an Android App Bundle from the same native game, independent of the signed resource bundle format.
## What Changes
Add explicit AppBundle output and device split verification for local projects, without changing default APK behavior.
## Capabilities
### New Capabilities
- `android-app-bundle`: Signed base module packaging and MuMu split verification.
## Impact
PowerShell Android tooling, JDK build-only verification, project deployment documentation. No application runtime API changes.
