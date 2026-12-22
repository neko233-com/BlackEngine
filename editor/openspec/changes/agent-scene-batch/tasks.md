## 1. Headless scene editing

- [x] 1.1 Reproduce ignored read revisions and validate the corrected CLI on a disposable project.
- [x] 1.2 Test source-preserving edits and final hierarchy validation in VM and native.
- [x] 1.3 Verify bounded array parsing, Unicode, exact IDs, field types and failure cases.
- [x] 1.4 Compare a real editor preview to patch and readback. Verify no-op, stale and invalid requests.
- [x] 1.5 Verify portable delivery and document platform limitations.

## 2. Evidence

On macOS arm64 using Wang Release 889B115949EF, the four source tests and six batch tests passed in VM and native. The headless Editor confirmed six pinned inspections, four refused writes, and a repeat with an unchanged modification time. The portable upgrade preserved an existing starter's identity and title, then committed both selected nodes at the predicted revision. See [editor verification](../../../docs/agent-local-edit.md). Other desktop hosts and interactive windows were not exercised.
