## Why

The Project browser, import checks and material watcher read Linux file attributes using offsets from glibc x86_64 struct stat. The arm64 layout differs. An incorrect file type can discard an asset, and an incorrect identity can leave a replaced asset stale.

## What Changes

- Use the Linux statx ABI to read type, link count, size, modification time and inode without following a final symbolic link.
- Reject incomplete records. Distinguish unavailable metadata from a missing path.
- Keep the Darwin and Windows metadata contracts and current platform gates.

## Capabilities

### New Capabilities
- `linux-statx-metadata` covers the editor host and directory cursor on little-endian Linux x64 and arm64.

### Modified Capabilities

None.

## Impact

Changes editor/src/Host.wang and adds a headless probe. Linux requires the existing glibc environment and a working statx entry. No new GUI dependency or automatic platform enablement.
