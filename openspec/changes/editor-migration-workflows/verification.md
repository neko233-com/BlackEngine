# Windows x64 · verification

- Isolated patched Wang CLI: set `$env:WANG_EXE=(Get-Item ../wang/target/editor-coff-snapshot/wang.exe).FullName` for this local build. The normal release CLI was not replaced. The package test uses the same compiler selection as the build and still checks its SHA256 against the MSI.
- 13 static checks including main and 12 UI probe sources: build/migration-4f86d03bf66d48008e93ae76bcbc02e2. No UI probes executed.
- `pwsh -NoProfile -File tools/verify-headless.ps1 -Full`: 66 files, 554 passed per backend, zero skipped, unsupported or failed (build/headless-aaec40c5fa37439281e81d25b0fd6497).
- Mock installation guard passed. Native editor linked with 66,155 actual .text relocations. MSI staging, extraction and offline repro passed; opt-in toolbar registered 5 commands with 0 frames (build/toolbar-package-3c39edb9621c44bd80bd56bd40a38432). MSI proof: build/msi-f5ca1305e2db4a0686fe8eca417c83be.
- Authorized local update (build/workflow-1f4e6f6d42d742028d2a0a066fa9d057/installed.log): 33376 exited normally; 27540 opened StudioMain maximized and responding, 1 process. Installed file matched dist SHA256 00B113810DA478CCD00FDDC73409945F0F0D055F3B82DCC31CFB9AF1AFAE89A8.
- No foreground interaction, screenshot parity or runtime child-window QA. See docs/workspace-interaction-audit.md for remaining gaps.
