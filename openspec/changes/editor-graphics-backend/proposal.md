## Why
The editor must not launch a previously built WGL executable when a developer selects Direct3D 12, or vice versa.

## What Changes
- Forward an explicit Windows backend from the template and Live bridges.
- Check the actual executable before reusing its profile capability.
- Verify graphics identity, isolated inputs, signed updates and restarts for two concurrent players.

## Capabilities
### New Capabilities
- `editor-graphics-backend`: Windows preview and local player selection.

## Impact
Only engine-owned preview bridges and checks. No installation, new game manifest field, change to account save keys or renderer implementation.
