## 1. Locked release
- [x] 1.1 Verify upstream main and release tag, upgrade manifest and lock.
- [x] 1.2 Verify cache, source boundaries, native editor startup and recording fixture.
- [x] 1.3 Update dependency references and validate specifications.
- [x] 1.4 Record decoded texture ownership, verify release and exercise the physical Full HD smoke path.

Windows x64 with wang-gui v0.2.0 at 039211c0a94ac6b032eccbdccfa75519390d7b81. Lock rejection tests, Git package GPU probes, texture readback, editor contract, 427 replay events across three sizes and both 1920×1080 smoke projects passed. The full engine suite and installer were outside this change.
