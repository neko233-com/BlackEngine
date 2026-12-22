## 1. Local dependency planning

- [x] List reviewed packages and validate aliases, shared requirements, plugin conflicts, Git pins and path packages.
- [x] Check the ChronoArena lock and cache without a network operation.
- [x] Validate project-relative dependency proposals in a disposable project with MMD, a tiled map reader and UI.
- [x] Verify isolated ownership and component behavior for the affected UI packages.
- [x] Track engine-tree packages whose non-local entries the upstream portable graph cannot consume.
- [x] Check real Player staging, package locks, retained and stripped library imports, and VM/native event timing.
- [x] Expand the verified Player candidate list from 20 to 24 aliases after checking SRP, APV, Live2D and VFXGraph in a common portable project root. Preserve the difference between direct declarations and transitive lock entries.
- [ ] Validate remaining catalog combinations on their native hosts. A listed package is not evidence of a shipping integration.

## 2. Focused Player evidence

- Run `pwsh -NoProfile -File ./tools/test-player-wbc-packages.ps1` from the repository root. The [macOS M4 run](../../../docs/optional-packages.md#四个依赖-jsonwire-的包) used Release `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F`. Four direct declarations produced six lock entries. Removing RenderGraph from the lock prevented publication. Explicitly requesting both leaves did not duplicate lock entries.
- The [PlayerGeometry exercise](../../../docs/player-modules.md#四库进入-player-的实际对照) kept eight vendor files at medium and none at high. Keeping Hud at medium with only APV, RenderGraph and VFX retained three vendor files. The update checks rejected restoring Hud to high and restoring SRP to the reduced medium inventory.
- Focused host VM and native each passed two catalog checks, three inventory checks and one staged HUD check. This exercise does not certify browser rendering, installer contents, physical devices or online activation.
