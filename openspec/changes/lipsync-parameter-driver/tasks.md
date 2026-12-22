## 1. Driver and offline track

- [x] Implement validated PCM16 streams with rational window timing, stereo RMS, configurable gate, attack, release, finish and reset.
- [x] Reuse the standard WAV inspector and build bounded seekable envelope tracks.

## 2. Integration and verification

- [x] Add a separate Live2D example combining declared LipSync IDs and authored motion with no renderer or native dependency.
- [x] Run focused ownership checks and VM/native tests for chunking, state transitions, malformed media, replay and parameter mixing.
- [x] Document usage, validation commands, timing conventions and unsupported inputs.

macOS, local debug Wang compiler. Ownership passed for 4 modules in the SDK test and 9 in the integration test. VM and native each passed 8 SDK tests and 2 integration tests, with no skips. The package README records the commands. No device capture or model rendering was exercised.
