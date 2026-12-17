## Why

Authoring a group of static props or a multi-part actor currently requires duplicating world positions in every mesh. Parent transforms should survive both direct builds and edited main scenes without a new runtime format.

## What Changes

- Accept stable parent IDs and local transforms on be.scene/1 authoring nodes.
- Validate the hierarchy in one bounded traversal. Bake world transforms before separating mesh kinds.
- Compare cooked vertices against independently authored flat fixtures and exercise rejected edits and old scenes.

## Capabilities

### New Capabilities
- `scene-parent-transforms`: Local transforms and validation for ordered scene forests.

## Impact

Engine lane owns tools/read-scene.ps1, tools/cook-scene.ps1, tools/player.ps1, tools/test-scene-parents.ps1, AGENTS.md, docs/players.md, docs/interface-lock.md. Editor lane owns the separate editor repo. BE2, shader attributes and runtime actor identities stay unchanged.
