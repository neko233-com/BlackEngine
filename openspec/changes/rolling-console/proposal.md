## Why

Support human review workflows without editor-specific player dependencies.

## What Changes

Bounded editor diagnostics

## Capabilities

### New Capabilities
- `rolling-console`: Bounded editor diagnostics

## Impact

Maintain a fixed ring with visible-row rendering, level filtering and collapse. Store bounded private diagnostic events outside projects. Rotate before exceeding 5 MiB or changing local date, retain seven archives in addition to current. Never persist arbitrary console text by default.
