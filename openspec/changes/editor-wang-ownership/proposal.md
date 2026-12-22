## Why

The original desktop entry mutated borrowed state, published borrowed containers and consumed moved values. An ordinary check could miss these defects. Automatic compiler fallback also made it hard to reproduce diagnostics between the engine, Editor and demos.

## What Changes

- Make the owner of each edit explicit. Keep stable callers and move mutation onto the responsible model.
- Use the same compiler selection policy for the engine, Editor and demos. Verify the private toolchain against the installed manifest before using it.
- Validate the complete asset target in the Editor host and preserve the script contract for rename and move.
- Select headless checks from affected entry points, and record exceptions by origin.

## Capabilities

### New Capabilities
- `editor-wang-ownership` checks current language and storage semantics for the native editor.

## Impact

Editor state, tools, supporting render and UI modules, project validation and headless test fixtures. No system installation or third-party package publication.
