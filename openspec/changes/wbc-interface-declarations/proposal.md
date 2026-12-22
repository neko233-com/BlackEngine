## Why

The Wang compiler writes virtual interface declarations as empty method slots while excluding them from the sidecar's unresolved implementation count. Counting every empty slot as an unresolved implementation rejects valid programs with dispatchable methods.

## What Changes

Validate ownership, method signatures and mirrored function tables before counting a declaration separately. Keep unlowered methods and externs blocked. Report a nonzero declaration count without changing receipts for existing images that contain none.

## Capabilities

### New Capabilities

- `wbc-interface-declarations` distinguishes validated interface declarations from missing executable code.

## Impact

The read-only Wang inventory reader, evidence binding, module receipt and focused fixtures. No compiler changes, new executable format or installation path.
