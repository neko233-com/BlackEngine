## Why

The IDE packages already plan navigation, including Wang diagnostics. The CLI currently stops at the plan, so a developer must manually transfer each file and cursor position to their editor.

## What Changes

- Keep existing IDE and task previews read-only.
- Add an explicit open action for the caller's trusted IDE and a project-relative Wang diagnostic report option.
- Check forwarded arguments with a temporary native Wang recorder.

## Capabilities

### New Capabilities

- `ide-file-open` — invoke an explicitly selected editor for one validated project document.

## Impact

Only the command in `tools/ide`, its PowerShell host, usage and tests change. No dependency, GUI, project settings or installation changes.
