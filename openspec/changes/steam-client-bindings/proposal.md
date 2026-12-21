## Why

The engine has a deterministic Steam simulation. Desktop games also need an explicit opt-in connection to the local Steam client without distributing Valve files or changing the default engine.

## What Changes

- Introduce the standalone Wang package BlackEngine-SDK-Steam.
- Bind the Steamworks flat initialization, ISteamUtils, callback pump and shutdown calls on desktop.
- Require the application to supply its expected App ID and own one client on the main thread.

## Capabilities

### New Capabilities

- `steam-client-bindings` exposes a guarded Steamworks client.

## Impact

Only the sibling package and this specification change. No engine dependency, redistribution, account mutation, automatic restart or publishing.
