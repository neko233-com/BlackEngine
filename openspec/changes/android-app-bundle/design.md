## Context
Use the existing Android build's original Wang AOT unit, native libraries, launcher resources, dex and identity. OpenSpec scope: tools/player.ps1, tools/pack-apk.wang.ps1, tools/android, tools/verify-project-build.ps1, tools/verify-player-texture.ps1, Android documentation, tests and this change. One owner.
## Goals / Non-Goals
Support a real signed AAB and matching device-specific split APKs. No publishing, credential provisioning, asset delivery service, billing, or claims of Play acceptance.
## Decisions
Use AAPT2 protobuf resources, bundletool and JDK signing. Preserve the ordinary APK path. AppBundle is a packaging option orthogonal to Bundle (BE4). Never sign release artifacts with development keys on release signing failure. Re-read all signed JAR entries and compare native and game payloads. Use existing installed-player probes for the split set, matching installed bytes, including the ABI split, rather than launching a universal APK. Never replace installed games for a split test.
## Risks / Trade-offs
Device splits need a separate local test signature and a separate application ID. Verify ELF and APK alignment without claiming a physical 16 KiB device. Do not modify SDK, debug keystores or system settings.
