## Context

Library.Path resolves a stable catalog ID to an object path within a package
root. The same ID may acquire new bytes. Different IDs can point at one object.
The bundle manager tracks manifest addresses and dependency closure, while
WorldStream owns chunk Prefabs. Neither owns the consumer's WAL1 payloads.

## Goals / Non-Goals

Manage one host cache per store at scene boundaries. Callbacks are synchronous.
The optional GL host owns completion markers. No filesystem deletion, background
threads or second asset format.

## Decisions

Resolve all requested IDs before callbacks. Freeze paths per slot. Deduplicate
paths in request order and acquire only cold objects. Keep the current slots
visible until staging succeeds. On rejection release staged objects in reverse
order. Commit new references before retiring the previous slot. Remove the last
reference before notifying the host. Use increasing store-local handles, reserve
zero for absence, and retain metadata only for live objects. Reject recursive
mutation from callbacks.

The optional retirement queue records counts for ordered prefixes of a host
list. The GL host inserts a fence only after the draw batch closes, flushes it
once and tests older fences with zero timeout. An unsignalled head stops the
poll. A failed test preserves the failed batch and every subsequent handle.
The explicit blocking drain waits before destroying all outstanding markers
and the unsealed suffix. The existing blocking mode remains the default.

Bound both ring slots and total cached objects, including in-progress loads.
Refuse new objects at capacity so Release can always enqueue every valid handle
without a wait. The limit counts objects, not bytes. Cache and slot mutations
belong on the owning render thread.

## Risks / Trade-offs

Atomic rollback requires temporary room for both scenes. The host must use one
consistent cache, clean up failed attempts and defer GPU frees until safe.
Readbacks verify rendered content. API object deletion and fence completion
provide no direct driver-memory measurements.
