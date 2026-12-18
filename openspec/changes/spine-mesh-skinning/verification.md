# Windows x64 · verification

Adjacent release Wang CLI: check src/lib/Spine43.wang passed. Five suites in tests/spine*.test.wang: atlas 10, mesh load 5, mesh sample 3, streamer 3, legacy 7 (28 each, interpreted and native; zero unsupported). BlackEngine-demo-25D tests/rig.test.wang 1/1 in each mode. Logs: build/mesh-3d9cbe880f0945459aff17184eb44475.
Editor rig_ui.ps1 (region and -Mesh) passed both original HWND pixel probes and snapshot rebuild. Asset sampling and preview only; not all platform player integration.
