## Why

The Project browser accepts F2 rename and Ctrl+Shift+M move on macOS and Linux, but the task launcher currently requires Windows handles.

## What Changes

- Run the existing GUID-aware PowerShell command asynchronously using separate arguments and a trusted host path.
- Protect an in-flight refactor through completion and return status and diagnostics to the console.
- Preserve Windows Job handling and the existing asset format.
- Allow an explicitly selected trusted source project to use the same native editor and locked private fonts on macOS and Linux.

## Capabilities

### New Capabilities

- `posix-asset-refactor` provides editor-side task admission, lifetime and completion for Project asset changes.

## Impact

Editor Host, Workspace, the project launcher, headless tests and editor documentation. The launcher provides the absolute pwsh path.
