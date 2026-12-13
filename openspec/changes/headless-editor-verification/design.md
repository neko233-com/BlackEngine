## Context
The repository contains both pure unit cases and separate executable window probes. Hiding an HWND after creation is not headless.

## Goals / Non-Goals
Run the audited unit cases only, with small machine-readable output. Do not simulate GPU checks, package or install.

## Decisions
Use a reviewed set of test names, reject unexpected discovery and project hooks. Launch the CLI without a console window, capture both streams, require complete strict summaries on both backends. Reject focus tests before setup unless a human expressly opts in. Remove focus requests from their Wang probes.

## Risks / Trade-offs
The allowlist requires review when adding unit cases. It is not a sandbox for untrusted Wang or modified dependencies. Foreground evidence remains separate.
