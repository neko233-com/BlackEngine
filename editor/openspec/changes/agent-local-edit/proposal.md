## Why

Headless callers need to discover supported targets, identify nodes without transferring a full scene and verify a localized edit before saving.

## What Changes

Expose capability discovery, paginated scene inspection and a read-only preview for the existing game and scene patch commands. Require an exact document revision for edits, show changed fields and predict the revision of a successful save. Keep player identity read-only and production edits on their own path.

## Capabilities

### New Capabilities

- `agent-local-edit` covers offline discovery, preview, application and rejection.

## Impact

Editor Project.Command, AgentEdit, headless CLI routing and focused tests. No new IPC, watcher, project format or asset importer.
