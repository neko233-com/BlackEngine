## 1. Engine registration
- [x] 1.1 Update tools/editor-tool.ps1 to register groups without running their commands.
- [x] 1.2 Describe the protocol and ownership in docs/interface-lock.md, docs/projects.md and AGENTS.md.

## 2. Verification
- [x] 2.1 Exercise the real Wang CLI on isolated fixtures, including old rows, groups, explicit command execution, invalid inputs and failed replacement.
- [x] 2.2 Validate OpenSpec in strict mode. Editor UI verification belongs to the Editor repository.

## Evidence

Windows x64, 2026-12-13: `pwsh -NoProfile -File tools/test-editor-tool.ps1` passed 25 registrations (valid and rejected cases) plus an explicit child invocation using the Wang release CLI. See `build/editor-tool-b9bda83a48584be1bb0a3eede80f1610/results.json`. A separate copy of the Editor API emitted the three rows from docs/projects.md; the report ran only in the separate command invocation. `openspec validate --all --strict --no-interactive` passed all 46 items.
