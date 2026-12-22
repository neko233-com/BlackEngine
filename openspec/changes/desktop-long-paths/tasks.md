## 1. Project assets

- [x] 1.1 Exercise a real GUID import, rename and lookup beyond 260 characters and reject overlong leaves on macOS.
- [x] 1.2 Cover module and audit path budgets in VM and native, without bypassing existing safety checks.
- [x] 1.3 Validate editor and script IDE path handling with ProjectPaths.test.wang on macOS. Strict VM and native each passed 5/5 on Release CAFCDCD1.
- [x] 1.4 Follow the POSIX Project prompt through the asset script in the macOS VM and native probe, including rename, move, collision and GUID verification.

## 2. Desktop host

- [x] 2.1 Validate the Windows application manifest inputs and Unicode path preparation with offline checks.
- [ ] 2.2 Verify an installed Windows build on a real long-path host, including file dialogs and re-opening.
- [x] 2.3 Verify macOS native project paths and the local bounded reader. Check Linux statx record decoding with synthetic input.
- [ ] 2.4 Verify Linux x64 and arm64 native filesystem queries and project operations on their respective hosts.
- [ ] 2.5 Verify Win64 manifest resource write/readback, the long CreateFileW probe, Windows Job behavior and the Wang long-path, alternate-root and link modes on Windows.
- [ ] 2.6 Verify actual keyboard and window-close events separately from the POSIX headless input and completion probes.

See [commands, versioned evidence and host boundaries](../../../docs/windows-long-paths.md).
