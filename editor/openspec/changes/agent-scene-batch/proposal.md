## Why

The shipped editor can query a page of nodes but can only edit one node per process. A parent and a child with matching actors may require a coordinated change. The editor also accepts an expected revision on individual reads without consistently checking it.

## What Changes

- Check supplied revisions on game and scene reads before resolving a selected node.
- Add a bounded, opt-in `--edits` array on scene preview and patch. Preserve single-node commands.
- Return an ordered per-node delta and a revision of the entire scene. Reject the complete request on invalid input or conflicts.

## Capabilities

### New Capabilities
- `agent-scene-batch` enables local, single-document changes with revision checks.

## Impact

Editor source operations, the existing headless command, discovery metadata, relevant source tests and user documentation. The change does not add project code execution, new network transports, or cross-file transactions.
