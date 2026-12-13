## 1. Export
- [x] 1.1 Add opt-in Android base module build and signed verification.
- [x] 1.2 Verify package identity, native payload, icons and alignment; reject incompatible requests and damaged content.
## 2. Device
- [x] 2.1 Build device APK sets and verify installed split digests, GPU frames, controls/audio for two isolated MuMu samples.
- [x] 2.2 Regress default APK and document commands, evidence and signing limits.
- [ ] 2.3 Validate physical ARM64 and production upload signing with authorized release credentials.

## Local evidence (2026-12-12)

See [Android App Bundle](../../../docs/android-app-bundle.md). Two native project AABs exported; original Windows installations and Android APKs rechecked, six asset copies per type. Two new-ID split installs: build/android-aab/7ada834c336e4744ab83044034f2cfbc. Static arm64-v8a delivery checks are not a device run. Local development signatures only; no upload or live HTTPS assertion. Keep open for 2.3.
