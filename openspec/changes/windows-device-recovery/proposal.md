## Why
A lost Windows GPU device currently terminates a running native session, even when the active scene and hot update are valid.

## What Changes
- Recover once per interrupted graphics operation, keeping game state and renderer choice.
- Provide a preview-only removal test, never a shipping fault switch.

## Capabilities
### New Capabilities
- `windows-device-recovery`: Recover D3D12 resources from verified live data.

## Impact
Windows D3D12 Player only; retained CPU upload data costs memory proportional to live resources.
