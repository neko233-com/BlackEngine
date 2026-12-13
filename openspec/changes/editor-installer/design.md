## Context
The current Editor is Wang native AOT with an adjacent wang-gui source dependency. Windows search uses a Start menu link. The engine and user projects must remain independently selectable.

## Decisions
Stage both packages preserving relative paths, reproduce the same executable from those files with the approved compiler, and require SHA-256 equality. WiX 5 per-user MSI uses a stable upgrade code, versioned source manifest, HKCU keys and a non-advertised BlackEngine-Editor shortcut. Resolve trusted paths only on installation. Unpack the MSI without running it and compare its entire cabinet to staging.

## Risks
Hashes detect corruption, not publisher identity. MSI and adjacent digest must come from a trusted origin. Repair should retain shortcut arguments. Interactive installation and keeping the editor open are operator actions, not packaging checks or login auto-start.
