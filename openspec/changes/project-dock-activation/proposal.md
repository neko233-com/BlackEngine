## Why

The Project panel needs to stay navigable in the narrow 2 by 3 workspace. Opening a script should direct the workspace to its configured IDE without first showing a text preview.

## What Changes

- Separate safe, explicit document activation from selection, inspection and process launch.
- Provide a compact, single-column Project layout with a folder switch, search, parent navigation and size information.

## Capabilities

### New Capabilities

- `project-dock-activation`: compact browsing and gated IDE requests.

## Impact

Editor browser view, native browser probe and the request contract consumed by the workspace. No project or player format changes.
