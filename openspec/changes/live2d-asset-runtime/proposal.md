## Why

Projects need an offline way to check Cubism sidecars and replay authored parameter tracks without executing an importer or granting asset names filesystem access.

## What Changes

- Introduce a standalone Wang package for version 3 model references, expression operations and motion curves.
- Check the declared relative paths against an explicit inventory. Expose eye blink and lip sync groups.
- Sample a caller-owned parameter state using supplied seconds and weights. Reject unsupported or corrupt candidates before replacing valid data.
- Add a read-only project inspection command that resolves an explicit model under assets, verifies its inventory, and reports motion samples, independent expression operations, textures and audio.

## Impact

The package has no native dependencies or third-party assets. A model reference inventory does not decode moc3 data, validate drawable IDs, simulate physics or render a Cubism model. Only the host has project access. Inspection leaves GUIDs, metadata and assets untouched.
