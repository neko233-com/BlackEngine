## Decisions
Use the exact ID web and the sibling engine's tools/export-web.ps1. Only explicit Build dispatches the export. Use the existing task lock, output console and gameplay prerequisites. Play still runs a local native player. No server, browser or upload. Mini-games are separate targets.
## Ownership
Editor integration and UI smoke are in this repository. Engine owns packaging, shaders and hardware QA.
