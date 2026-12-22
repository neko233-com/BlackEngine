## 1. Offline binding

- [x] 1.1 Initial integration test failed with missing overlay.ps1. Reviewed binary build and symbols flags, Git manifest checks and existing cache normalization.
- [x] 1.2 Verified original pins, bounded local imports and staged copy digests. TidalGarden's additional skinned-mesh GUI selector initially failed; the identical verified binding now resolves to the same local GUI. Ownership passed on 64 modules.
- [x] 1.3 [Offline tests](../../../docs/offline-gui-overlay.md) used a private runtime with no Git on the consumer PATH. Both the editor diagnostic and Dungeon2D built, hit the installed native cache and ran without windows. Wrong sources, out-of-root paths, modified and unexpected files were rejected.
