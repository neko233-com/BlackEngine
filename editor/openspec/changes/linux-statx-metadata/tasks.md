## 1. Shared Linux metadata

- [x] 1.1 Verify statx offsets and masks against Linux UAPI, add the headless fixture before implementation and reproduce the missing decoder.
- [x] 1.2 Require complete statx fields, reject invalid size and nanosecond ranges, preserve watcher identity and cache the function on the directory cursor.
- [x] 1.3 Run strict ownership, VM and native on macOS with the synthetic Linux layout and real local files. See [commands and results](../../../docs/linux-statx.md).
- [ ] 1.4 Run the same file and cursor probe on Linux glibc x64 and arm64. Verify capability diagnostics on a host lacking statx support.
