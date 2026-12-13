## Why
The installed Editor is a console executable. Launching it outside Hub can create a terminal that displays the GPU diagnostic.
## What Changes
Use a native Windows GUI executable in dist and the MSI. Preserve the existing entry point, CLI modes and project arguments.
## Capabilities
### Modified Capabilities
- editor-installer: verify the GUI subsystem and standalone launch.
## Impact
Editor build, package and tests only. No project or Hub settings change.
