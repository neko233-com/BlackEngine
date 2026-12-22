## 1. Data library

- [x] Read bounded model declarations, preserve groups and paths and verify the supplied file inventory.
- [x] Read and apply weighted expression operations without mutating a pose on invalid input.
- [x] Validate and sample timed motion curves, including loop and interpolation boundaries.

## 2. Verification

- [x] Exercise original fixtures with ownership checking and scoped VM and native tests. On macOS arm64, Model 3/3 and Playback 6/6 passed on each backend. A temporary path dependency also passed the README example on both.
- [x] Document the supported subset, reproducible commands, official format references and explicit limits in packages/BlackEngine-Live2D/README.md.

## 3. Project inspection

- [x] 3.1 Test the project path and sampling contracts before implementing the inspector. The initial strict run failed on the missing Live2DInspect module. Both tests passed in VM and native with the implementation, and ownership passed.
- [x] 3.2 Run the native tool from the project directory, validate declarations before following references and sample the complete supported set. At 500 ms the fixture returned 4 for Face.X and 2 for the independent expression.
- [x] 3.3 Exercise a disposable project, including invalid paths, links and corrupt assets. On macOS arm64 tools/test-live2d-asset.ps1 accepted five declared files and rejected 11 invalid cases including a stale model digest and two links. File lists and hashes were unchanged.
