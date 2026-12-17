# Proposal

## Why

The opt-in Spine package currently exposes a synthetic software atlas. Editor and game consumers need the same bounded reader and real source pixels without duplicating geometry or trusting arbitrary project files.

## What Changes

- Add bounded skeleton loading, a single-page text atlas reader and pose-to-region sampling.
- Preserve the existing package path, trusted loader, track API and synthetic software renderer.

## Capabilities

### New Capabilities

- `spine-atlas-sampling`: validate text assets and expose ordered textured quads.

### Modified Capabilities

None.

## Impact

Engine library, Wang regression tests and docs only. No new runtime, platform host, renderer or file access.
