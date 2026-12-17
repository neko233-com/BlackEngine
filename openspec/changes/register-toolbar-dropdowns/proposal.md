## Why

Project authors need a compact way to register related actions without modifying the native editor or adding business-specific menus to every new game.

## What Changes

Allow a project-owned toolbar dropdown and its ordered child commands in the existing BEUI1 registration stream. Keep ordinary five- and six-field rows unchanged.

## Capabilities

### New Capabilities
- `toolbar-dropdown-registration`: Validate and publish flat groups in a trusted project toolbar.

## Impact

The engine owns the registration script and CLI tests. The adjacent Editor owns its API, parser, display, interaction and confirmation prompts. No changes to the player or templates.
