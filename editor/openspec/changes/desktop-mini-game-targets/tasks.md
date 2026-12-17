## 1. Authoring
- [x] 1.1 Full HD desktop guidance, window and native acceptance probe
- [x] 1.2 Target pages, host dispatch and validation
- [x] 1.3 Run the editor and engine integration gates
- [x] 1.4 Package, install and verify the maximized editor

## Windows x64 evidence
- Native 1920 × 1080 client-area readbacks, including both Build Settings targets, independent exports and unsaved prefab rejection: build/damage-ui-abfbbb323c584c659a255eec2ef2eb12. The target-only probe does not claim foreground drag coverage.
- Wang: 408 tests on each backend. OpenSpec: 49 items. Published to the local machine only: build/msi-bc36b94662b94263bdb273ff93901846 and build/studio-release-5ca4048e575046059b30f9198bf91bcd/installed.log. Registered StudioMain reopened maximized.
- Separately exported CharmArena in the local projects directory; both platform packages passed offline host, WebGL replay, and all three choice paths at tick 2057. WeChat CLI reports a disabled service port; Douyin CLI import timed out. No device or upload result.

## WebGPU-only revision
- [x] 2.1 Replace the legacy export contract with WebGPU-only targets, require the renderer and inspect each native UI export.
- [x] 2.2 Recheck 408 interpreter and 408 native tests (build/damage-batch-e6278475fcc34d39b56347700ec79832), both 1920 × 1080 targets (build/damage-ui-e0ffe56e2d514855860cedb11ff54284), package (build/msi-ca6faf576d6e4052aa451ebbd6d56dfa) and local install (build/studio-release-52bc4abb231e443fb8b2f57e89769a8e/installed.log). StudioMain reopened maximized.
