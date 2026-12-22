## 1. Local importer

- [x] 1.1 Implement bounded gzip and checked Unity tar pairing with VM and native tests.
- [x] 1.2 Classify portable media and source-only files, skip code, and reject unsupported native Unreal input.
- [x] 1.3 Wire guarded inspect, stage and import into the CLI and reuse asset library verification.

## 2. Validation

- [x] 2.1 On macOS, exercise a synthetic mixed package, index preservation on rejected input, object reuse and VM/native readback.
- [x] 2.2 Check the large stored-block case, source-only stage, malformed loose files and a standalone GLB.
- [x] 2.3 Verify source retention, project library readback and converted PNG pixels on a user-supplied Unity package.
- [ ] 2.4 Verify an actual Unreal Editor export.
- [ ] 2.5 Repeat on Windows and Linux.
