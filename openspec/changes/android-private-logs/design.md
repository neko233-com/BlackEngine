## Context
The shipped Android application has one process and currently logs to logcat. Keep existing probes operational without persisting raw messages.

## Goals / Non-Goals
Provide UTF-8 records with severity, timestamp, event category and selected numeric data. Never persist application identity probes, untrusted input, paths, URLs, HTTP bodies, exception messages or credentials. Not a crash reporter, gameplay replay or upload facility.

## Decisions
- Single asynchronous bounded writer under app-private no_backup/logs. Keep the activity and GL thread off file writes. Dropped events and I/O failure do not stop gameplay.
- New file for a process, local date change or before exceeding 5 MiB. Preserve seven archives plus current, only own file names. Serialize writes using the JVM executor.
- Exercise the same writer on device with a temporary build-only harness in an isolated private subfolder, not system time changes. Validate actual production log creation too.

## Risks / Trade-offs
Android can kill queued records on abrupt process exit; this is best-effort. No external storage, privileged log access or OS time mutation.
