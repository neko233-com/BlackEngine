## Decisions
- Gameplay Build, Verify, Play and project Live accept wgl (default) or d3d12. Reject other operations rather than claiming a software or user-supplied player changed graphics APIs.
- Rebuild to a unique directory and inspect the PE import directory, not stale logs or a user-editable backend label. Keep the stable Game.exe, shortcut and BEPROFILES1 ABI. Serialize publication. Duo reads the executable under the editor's file pin; profile lookup verifies the actual executable under a read handle and returns only its ID.
- Share backend-neutral source cook data, not executable identity. Live gets a fresh native directory, cache and session key. A profile's save is portable across backends but isolated by application and player.

## Ownership and verification
Engine: tools/templates.ps1, tools/live-graph.ps1, tools/windows preview/profile bridge and its tests. No host or editor changes in this lane. Exercise the two backend directions and a two-player D3D12 run in disposable directories.
