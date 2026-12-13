## Why

Teams need to place shortcuts near Play and rapidly review content without modifying or redistributing the editor.

## What Changes

Project-authored commands and desktop menus

## Capabilities

### New Capabilities
- `project-toolbars`: Project-authored commands and desktop menus

## Impact

Use an editor-only Wang package under Editor/; one explicitly trusted generation run publishes a bounded immutable toolbar snapshot. Read data only on open. Keep last valid commands while a file is changing. Separate custom command entry points require per-click trust. Present searchable, virtual menus and desktop shortcuts. Keep HTTP and WebSocket services optional and separately stoppable.
