## Why

Games need a shared, optional dialogue presentation and story branching framework with deterministic fixed-step behavior, without adding dialogue runtime or dependencies to the engine core, default templates, or player builds.

## What Changes

- Add `packages/BlackEngine-DialogueManager` as a dependency-free pure Wang package (`BlackEngine-DialogueManager` 0.1.0, `entry = "src/Lib.wang"`).
- Define and validate the `blackengine.dialogue/1` JSON script format with canonical `EncodeScript` round-trip.
- Provide `Manager` with deterministic typewriter `Step`, auto-advance, choices, conditions, flags/vars/seen tracking, locale speaker aliases, typed events, action commands, and JSON snapshot/restore.
- Provide optional `src/StoryBridge.wang` converting Story233 Markdown to scripts and scripts to `blackengine-dialog` `Box`, not imported by `Lib.wang`.
- Add VM and native headless tests and `tools/test-dialogue-manager.ps1`, plus package READMEs, integration guide, and this OpenSpec change.

## Capabilities

### New Capabilities
- `dialogue-manager-framework` defines an optional, deterministic dialogue manager package, script format, runtime API, and opt-in Story233/dialog bridge.

### Modified Capabilities

## Impact

Only `packages/BlackEngine-DialogueManager/**`, `docs/dialogue-manager.md`, `tools/test-dialogue-manager.ps1`, and this OpenSpec change are added. No engine core signatures, templates, interface lock, player builds, or tag manifests change.
