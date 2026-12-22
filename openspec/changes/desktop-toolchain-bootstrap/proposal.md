## Why

A fresh desktop install can fail before the editor opens when the Wang executable, Git, or GitHub is unavailable. A mirror must be able to supply bytes without controlling which executable is trusted.

## What Changes

- Stage a host-specific Wang and GUI runtime from trusted release inputs.
- Prepare a per-user verified cache without first needing Wang or Git. Allow offline use and explicit mirrors. Preserve the normal Git checks for developers.
- Register optional, prebuilt native desktop applications and let the installer host verify one before dispatch without a compiler, Git or linker.

## Capabilities

### New Capabilities

- `desktop-toolchain-bootstrap` covers release staging, verified acquisition and cache repair.

### Modified Capabilities

None.

## Impact

The PowerShell host runs before Wang. GPU readiness and packaging integration are separate checks.
