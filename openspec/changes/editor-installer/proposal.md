## Why
Developers need a searchable per-user editor install and a matching inspectable Wang source distribution without requiring a fixed development checkout.

## What Changes
- Build BlackEngine-Editor 0.1.0 x64 MSI from the existing release executable and a verified source snapshot.
- Bind explicit trusted project and engine paths at install time.
- Check MSI identity, native binary/source hashes and shortcut data separately from installation.

## Capabilities
### New Capabilities
- `editor-installer`: source-backed per-user Windows editor distribution.

## Impact
New packaging and explicit deployment scripts. No changes to the editor executable or startup behavior.
