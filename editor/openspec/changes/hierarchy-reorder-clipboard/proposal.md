## Why
Hierarchy authors cannot position siblings precisely or paste a snapshot after subsequent edits. These are normal human authoring operations, not project toolbar extensions.

## What Changes
Support stable sibling moves with a visible insertion line, keyboard nudges, and in-session scene node copy and paste. Use existing history and save checks.

## Capabilities
### New Capabilities
- hierarchy-reorder-clipboard: sibling order and scene clipboard

## Impact
Editor only. No new scene schema, parent transform, automatic script execution or external clipboard reads for scene commands.
