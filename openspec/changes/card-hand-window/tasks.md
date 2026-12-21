## 1. Native window

- [x] 1.1 Resolve and lock wang-gui. A clean project-local WANG_HOME resolved tag v0.3.3 to 272c580254fddfc210600609ddd042a1499f6961.
- [x] 1.2 Reuse hand rules and render native textures.
- [x] 1.3 Verify macOS launch, bounded pointer replay and GPU capture. Apple M4 405 by 720. Four PNG checksums matched an isolated CardBattle 76c30cd plus the new example. Initial and cancelled frames both hashed to 4271721772074138 with 1058 blue samples. Physical input and Windows/Linux remain unverified.

## Reproduction

Run [the native sample](https://github.com/neko233-com/BlackEngine-template-CardBattle/tree/c27519a/examples/HandWindow) with smoke mode. The application uses unmodulated textures while pinned to v0.3.3. The [independent GUI fix](https://github.com/neko233-com/wang-gui/commit/fd83d3d) verifies white, RGB and alpha with native hardware readback.

- [ ] Switch the sample to a released tag containing the fix, remove the temporary color override and repeat the GPU regression.
- [ ] Confirm physical pointer input. The standalone executable was unavailable to the macOS UI driver and the bounded once-mode test timed out.
