## Why

Compiler status cannot tell a freshly installed user whether the native GUI can resolve host APIs or whether a graphics driver can create an accelerated context.

## What Changes

Add a native JSON diagnostic with a windowless loader check, a separate current-context check and an opt-in macOS CGL readback. Reuse the locked GUI, GL resolver and render target pool. Probe missing exports without terminating the process. Check Linux display connectivity and GLX availability before window creation.

## Capabilities

### New Capabilities
- `desktop-runtime-check` — distinguish runtime dependencies and real context evidence.

## Impact

The diagnostic can be compiled in the engine checkout and distributed separately. The editor runs preflight before opening its workspace and checks the activated GL context before loading fonts. Project-only commands remain independent of graphics. No OS, driver, package pin or installation changes are required by these checks.
