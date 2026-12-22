## Context

An engine installation contains a verified native application inventory. Wang can consume validated source using path dependencies. A consumer should not require Git for offline reopening.

## Goals / Non-Goals

Portable developer tooling, not player code updates or an alternate way to load remote code.

## Decisions

Use the Wang native fetch application as an optional provider with a bounded protocol. Use an immutable destination tied to the expected commit. A mirror changes transport only. No checkout, hooks or edits in the user's working tree during preflight.

## Risks / Trade-offs

The installed tool and a compiler built from a local checkout are distinct trusted origins. A missing optional feature must return an actionable diagnostic.
