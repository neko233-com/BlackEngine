## Why
A user can create a hierarchy but cannot duplicate it, copy a child, or delete a collapsed branch as one object. A cut must never leave descendants orphaned.
## What Changes
- Make copy, duplicate and delete operate on whole selected subtrees.
- Add Paste as Child with explicit local and world transform choices.
- Validate the entire resulting scene before adding one history entry.
## Capabilities
### New Capabilities
- `hierarchy-branch-clipboard`: stable-ID tree editing in the native Scene workspace.
## Impact
BlackEngine-Editor source model, hierarchy and menus, Wang and HWND tests. No runtime schema change.
