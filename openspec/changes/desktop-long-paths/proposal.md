## Why

The editor and asset pipeline still refuse valid deep directories before the host can open them. A long Windows path, a single overlong filename and a file byte budget require independent checks.

## What Changes

- Support portable project paths up to 4096 UTF-16 code units including sidecars. Preserve component, root, symlink, device, metadata and byte checks.
- Use modern Unicode file access and long-path-aware Windows application manifests. Preserve the user's system policy and keep release evidence per OS.

## Capabilities

### New Capabilities
- `desktop-long-paths` for editor, tools, build and desktop app identity.

## Impact

Touches the project browser, GUID and build readers, module selection, audit variants and Windows app build tooling. Existing identities, paths on disk and package formats stay intact.
