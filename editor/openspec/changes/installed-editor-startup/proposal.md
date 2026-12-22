## Why

Double-clicking a desktop installation should open an editable project without a shell, a source checkout or compiler tools. The shipped project must remain read-only.

## What Changes

- Resolve the application from the running executable and the installed desktop manifest.
- Copy the reviewed Demo3D seed once into the user's projects directory. Preserve existing work and reject collisions.
- Include a no-window startup check that follows the same path through project loading.

## Capabilities

### New Capabilities

- `installed-editor-startup` covers desktop installation discovery and safe first use.

### Modified Capabilities

None.

## Impact

Installed startup runs inside the native Editor process. Existing explicit project and engine commands remain independent.
