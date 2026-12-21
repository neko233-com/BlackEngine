## Context

BlackEngine keeps the deterministic offline model in its own repository. Steam client startup belongs to the game host, outside the simulation tick.

## Goals / Non-Goals

Offer desktop startup, App ID verification, overlay capability, pumping and shutdown. No user authentication, callback registration, game server, store, achievement writes, mobile or web support.

## Decisions

The sibling repository owns its API contract and tests. Use one typed extern adapter per desktop loader name and inject it into a shared Wang lifecycle. Resolve the versioned utils interface only after successful initialization. Shut down once on mismatch or unavailable interface. Tests inject a recording driver and never imply a live Steam session.

## Risks / Trade-offs

Valve exports and ABI depend on the supplied redistributable. Missing libraries or exports stop at the Wang loader. The caller serializes access and owns one process-wide session. Check host compilation separately from actual Steam client integration.
