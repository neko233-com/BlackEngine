## Why

A BPK1 release binds a single player scene and optional audio. Repeated editing, localization and multiple levels need stable, readable identifiers, shared dependencies and selective downloads instead of duplicating every release.

## What Changes

Extend signed BE4 with BPK2 named assets, composable packages and a selected closure. Add a deterministic publisher, source graph and dependency-aware cooking. Use the existing validated payloads and atomic player generation on every host.

## Capabilities

### New Capabilities

- `asset-graph`: named asset dependency resolution, incremental cooking and signed selective delivery.

## Impact

Publishing tools, Windows updater, Android, WebGPU and iOS update hosts. Not a new executable code channel. BPK1 remains a separate fixed catalog.
