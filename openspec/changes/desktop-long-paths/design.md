## Context

PowerShell counts UTF-16 units while Wang indexes Unicode characters. Count each supplementary scalar as two units at file boundaries.

## Goals / Non-Goals

Remove short-path assumptions for owned inputs. Preserve rejection of unsafe aliases and traversal. A virtual path budget does not claim that a given host or filesystem can create every legal project path.

## Decisions

Use one total project budget of 4096 units. Include the five-unit .meta suffix for a sidecar. Include the six-unit _audit suffix for a variant. A filename component must fit the destination volume. Use bounded sibling temporary names. Keep traversal and memory budgets independent. Test PE manifests and the real Windows host separately.

The Project prompt validates the complete relative target before dispatch. F2 passes a filename in the current directory. Move passes the full project-relative destination. Windows retains its Job-based script launcher. The macOS and Linux asset tasks use the launcher-provided physical pwsh path and separate arguments, wait for completion and defer normal close while busy. See [POSIX asset operations](../../../editor/docs/posix-asset-refactor.md).

On little-endian Linux x64 and arm64, the editor requires glibc statx for file identity and no-follow metadata. An unsupported or incomplete result cannot authorize creation as a missing path. See [Linux metadata](../../../editor/docs/linux-statx.md). The Wang VM and native runtime have their own file access tests and target checks.

## Risks / Trade-offs

Some third-party tools and host policies may still reject deep paths. Propagate errors and leave the prior state usable. Never change registry policy or silently shorten project names.
