## 1. Selection

- [x] Validate graph isolation, disabled / low / medium / high, explicit preservation, exclusions, filters, missing required edges and cycles.

## 2. Build and use

- [x] Compile two distinct sets from one small project and verify artifact membership and the generated module receipt.
- [x] Reject a candidate using an omitted module, missing evidence, mismatched target or wrong identity.
- [x] Verify a compatible candidate and document scope, failure recovery and remaining runtime distribution requirements.

## 3. Release boundaries

- [x] Generate an initial policy from real imports without overwriting a project or losing the Windows Duo entry.
- [x] Verify that the high-level 2D and 3D Player stages reference the same project modules as the WBC archive and can step and reset two independent instances on the host.
- [x] Keep the Editor override in the selected project and block unsupported build modes in headless tests.
- [x] Exercise cache hits, content changes, bounded eviction and writer exclusion.
- [x] Remove implicit legacy sidecar lookup from the four normal Player roots and check the resulting dependency graphs.
- [x] Verify Windows resource and mobile container fixtures using real gameplay WBC and reject broken packages before publication.
- [x] Normalize platform filters, reject invalid selections, and verify the selected Player dependency closure with two optional packages.
- [x] Bind the project build number and Web canvas to the correct inventory and WASM file. Reject mixed snapshots in the Web and mobile fixtures.
- [ ] Verify the Editor controls in a real window and inspect platform-built EXE, APK, AAB, iOS and Web distribution artifacts on target hosts.
- [ ] Resolve the borrowed return contract of the generated gameplay frame buffers without allocating or copying full batches on every frame.
- [ ] Validate signed WBC activation, layout migration, anti-rollback and device execution independently of compatibility preflight.

## 4. Focused evidence

- [x] Cross-check the 24 local Player candidates in [OptionalPackages](../../../src/tools/OptionalPackages.wang) against the [catalog assertions](../../../tests/OptionalPackages.test.wang). Twelve aliases use their package source graph and twelve restrict imports to a reviewed entry and specific dependencies. Candidate count describes eligibility. Actual membership comes from the verified `compiled` list and `imports`.
- [x] Record the [Player staging controls](../../../docs/player-modules.md#可选库随导入关系裁切). High keeps `action_timing` and removes `motion` with its only consumer. Medium keeps both. Updating high with medium fails with `module_not_in_player`. The separate seven-library sample also rejected reintroducing PostFX.
- [x] Check four independent consumers using `pwsh -NoProfile -File ./tools/test-package-wbc.ps1` on macOS M4, Release SHA-256 `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F`. All four passed ownership checks. The `server` archives had 112 VFXGraph, 119 SRP, 111 APV and 110 Live2D executable methods with no unresolved or skipped entries. [Execution evidence](../../../docs/player-modules.md#独立包的-wbc-复验) compares source VM to a separate executable WBC image for each consumer.
- [x] Reproduce the original 20 vs 24 catalog mismatch and the failed SRP import. Require the reviewed sibling edges from SRP to RenderGraph and VFXGraph to VFX, plus the private GraphFile and Document imports. Reject wrong parents, missing edges, direct private imports and edited receipts. Two catalog and three inventory tests passed per host VM and native, with ownership checks.
- [x] Verify [four-package Player staging and readback](../../../docs/player-modules.md#四库进入-player-的实际对照) using `pwsh -NoProfile -File ./tools/test-player-wbc-packages.ps1` and the same compiler. Medium produced 14 modules / 249 methods / 8 vendor files and high produced 3 / 4 / 0. The staged Hud test passed on host VM and native. A missing RenderGraph lock prevented output. Restoring Hud to high was rejected. With Hud retained at medium, the 9 / 171 / 3 direct-dependency control rejected restoring SRP. No platform packaging, signing, browser, graphics or live update ran.
