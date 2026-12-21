## Why

Projects need a runnable example of combining independent optional libraries without bringing them into every engine build.

## What Changes

- Add a stand-alone Wang card reward sample that consumes Input, Inventory, Camera2D and Tween using tagged Git dependencies.
- Pin direct and transitive commits and document runtime and static check results separately.

## Capabilities

### New Capabilities
- `optional-gameplay-sample` demonstrates one encounter with optional game libraries.

### Modified Capabilities

## Impact

Only examples/optional-gameplay and this change own files. No shared signatures or engine dependencies change.
