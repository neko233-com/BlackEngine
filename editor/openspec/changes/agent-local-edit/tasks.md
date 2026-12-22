## 1. Local commands

- [x] 1.1 Reproduce the missing preview path and test discovery, changed fields and malformed edits.
- [x] 1.2 Share the transformation and preserve save conflict detection.
- [x] 1.3 Compare VM and native tests and exercise the actual headless Editor on a disposable project.
- [x] 1.4 Cover query matching, source order, exact integer tokens, bounds and revision pinning on the real headless entry.

## 2. Evidence

The initial test lacked the AgentEdit entry. A separate regression captured formatted game settings producing multiple output lines. On macOS M4 the focused VM and native tests each passed five cases with ownership checks. A disposable Demo3D project exercised headless discovery, scene preview and patch, device and speed changes, no-op detection and seven rejection checks. See the [commands and limits](../../../docs/agent-local-edit.md). No GUI or installed release was exercised.

The query tests first reproduced the missing AgentEdit.Query entry. Both additional cases passed in strict VM and native. A separate disposable Demo3D project with 559 nodes yielded 512 matches and a 306-byte first page for two rows. Reading the last page with the original revision succeeded. A preview and patch used the resulting stable ID and agreed on the next revision. Six invalid combinations and a stale page failed without modifying files.
