## Why
Project currently uses generic symbols, making art hard to distinguish. Common player edits and build checks require switching between unrelated panes.

## What Changes
- Add bounded, real previews in Project and a selectable channel Inspector. Image selection is the read-only exception to the existing select-before-open rule.
- Provide bilingual Project Settings and Build Settings panels using the existing document and task operations.

## Capabilities
### New Capabilities
- texture-settings-workspace: Project artwork selection and editor configuration workflows.

### Modified Capabilities
None archived yet.

## Impact
Editor only: browser, GPU image loading, Inspector, command menu, modal routing, tests and documentation. No engine, hub, wang-gui or game schema changes.
