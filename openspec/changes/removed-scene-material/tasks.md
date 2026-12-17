## 1. Implementation
- [x] 1.1 Validate and normalize removed materials in the shared scene reader.
- [x] 1.2 Document the scene authoring contract and unchanged BE2 encoding.

## 2. Verification
- [x] 2.1 Compare actual primitive and GLB cooks, check ID 1 defaults and reject invalid declarations.
- [x] 2.2 Run strict OpenSpec validation.

## Evidence
- `pwsh -NoProfile -File tools/test-removed-scene-material.ps1`: ID 1 and ordinary legacy defaults, neutral cube and GLB actor 7 (all vertices checked), hierarchy vs flat BE2 equality, 20 rejections preserving the last good output. Evidence directory: build/removed-material/47e16c75773544329c608cefafcffcfc.
- `openspec validate --all --strict --no-interactive`: 76 passed. No editor, player, full engine matrix, installation or device test in this targeted pass.
