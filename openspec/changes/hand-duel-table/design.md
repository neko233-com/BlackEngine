## Context
The independent CardBattle template uses three fixed lanes with card IDs. The collection uses its own inventory ledger. Neither represents a summoned creature.

## Goals / Non-Goals
Verify a continuous gesture, cancellation, changing spacing and unit combat. Keep the collection intact. No AI or network opponent.

## Decisions
Duel owns integer rules and deterministic unit IDs. Fan owns rendered poses and inverse hit testing. The table owns capture, aim, animation and mapping to the window. Cards and units share portraits while using different frames, statistics and actions.

## Risks / Trade-offs
Use fixed input trajectories and a native pointer test. Window readback cannot establish physical input latency.
