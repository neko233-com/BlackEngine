## Why

A ten-map character needs 306,743,296 bytes for just the decoded RGBA planes. Keeping every plane through the last upload amplifies peak memory and repeated temporary allocations. The same risk affects any character imported by a project.

## What Changes

- Retain the independent decoded-image API for clients that need pixels.
- Give native viewers and headless validation the same sequential, budgeted decoder.
- Bound texture upload bands, reuse one mesh staging area and retire partial GPU objects on failure.

## Capabilities

### New Capabilities
- `skinned-upload-memory`, bounded transient storage for character preparation and upload.

## Impact

Wang PNG, SkinTextures, SkinUpload, skinned-mesh and ModelStudio. No changes to authored files, GPU output resolution or asset IDs.
