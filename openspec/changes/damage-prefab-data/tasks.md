## 1. Typed document
- [x] 1.1 Parse, encode and edit the strict component contract.
- [x] 1.2 Track undo and redo separately from scene history.

## 2. Storage
- [x] 2.1 Lock, compare, replace and verify the existing file.
- [x] 2.2 Exercise valid and invalid values on both Wang backends, then run tests/damage_storage.ps1 and strict OpenSpec validation.

Windows x64: 7 document tests and 18 storage probes passed on each of the interpreter and native backends. Storage evidence: `build/damage-storage-5e322fb181e04118a581c5a47fba75c4`. These probes use temporary projects and do not certify the desktop UI or installed player.
