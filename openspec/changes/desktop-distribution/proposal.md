## Why

The editor and desktop demos should launch on a supported workstation without a build environment. Current tool packages contain source checkouts and a shell shortcut.

## What Changes

- Plan a target-specific installation and stage prebuilt apps, private compiler, locked GUI, fonts, and a first project from reviewed files.
- Keep player releases separate. Keep the Windows ZIP and opt-in MSI routes on the same native payload.

## Capabilities

### New Capabilities

- `desktop-distribution`: verified host-local staging of a desktop installation.

## Impact

Desktop release scripts, template consumption, installer authoring, and local verification.
