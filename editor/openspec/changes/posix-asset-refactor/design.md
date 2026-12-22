## Context

Moving an asset and its sidecar involves multiple writes. The PowerShell operation compensates for normal exceptions. Killing it mid-transaction can separate these files.

## Goals / Non-Goals

Keep the UI responsive, preserve caller validation and complete accepted refactors before a normal shutdown. Do not replace the Windows job runner or claim cancellation, streamed logs, an enforced timeout, or crash recovery.

## Decisions

Pass immutable strings into a single Wang task. Build the argv list inside it using the actual script and checked target, with no command string parsing. Capture completion through a one-reply channel. Only the UI mutates the task handle. Poll before joining. Reject second launches and defer ordinary close while a result is outstanding.

## Source projects

Share the source-project startup path between interactive use and the existing inspect command. Pass absolute engine and project arguments, set the child working directory to the selected project, retain the sandbox, and copy the locked GUI's two private fonts next to the cached executable's disposable copy. Require an explicit project for ordinary source windows. Installed binaries and Windows launch choices stay unchanged.

## Risks / Trade-offs

A stalled child delays a requested close. Sys.Exec exposes only the final response, without a native child handle. The launcher is responsible for identifying its own trusted pwsh binary.
