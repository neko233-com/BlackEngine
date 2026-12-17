## 1. Independent dependency
- [x] 1.1 Pin the upstream GUI Git revision and remove source-tree assumptions.
- [x] 1.2 Resolve fonts, source checks and packaging inputs from the pinned checkout.
- [x] 1.3 Verify native GUI and editor builds, fixture substitution and OpenSpec.

## 2. Reproduction

- [x] 2.1 Verify a cold install and a second cached install without changing the project lock. Reject modified cached sources.
- [x] 2.2 Test both lock formats and malformed bindings with tools/test-gui-lock.ps1. Run the editor in 2D and 3D with --inspect player and replay the headless GUI fixture.
