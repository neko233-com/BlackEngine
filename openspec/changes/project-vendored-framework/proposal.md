## Why
The desktop development project can resolve import fw after source installation. The player uses an isolated compiler tree containing only the project's src folder. Code that uses the framework is not portable to that tree.

## What Changes
Stage the explicitly installed copy with a minimal manifest, without adding an engine dependency. Provide opt-in 2D and 3D gameplay examples and validate the resulting controls in player builds.

## Impact
Project gameplay builds only. No compiler, runtime ABI, default project, published dependency or implicit project hook changes.
