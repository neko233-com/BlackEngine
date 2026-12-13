## Why
Some drivers let PrintWindow return success with white pixels for an OpenGL client, preventing independent measurement of embedded players.

## What Changes
Handle Windows client print requests using the current WGL player's own GPU frame. No desktop capture or routine frame readbacks.

## Capabilities
### New Capabilities
- `windows-wgl-capture`: On-demand WGL client printing.

## Impact
Only the WGL player platform shim. The Editor, D3D12 renderer and project files do not participate.
