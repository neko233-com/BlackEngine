## Context

A single owner advances a bounded number of small work units. Logical Game, Render and RHI lanes may own separate queues.

## Goals / Non-Goals

Support arbitrary operations including variable-length work. Do not require a network loader, host threads or special compiler primitives.

## Decisions

The host supplies monotonically increasing frame numbers and a monotonic microsecond clock. Only one chunk can be outstanding per scheduler. A deterministic claim quota remains available even on hosts with coarse clocks. Finite ranges use a zero-based cursor. Open tasks own their continuation. Slots are reused, while task ids increase. Aged requests eventually outrank new higher priority work.

## Risks / Trade-offs

Budgets are cooperative and checked at dispatch, so callers must bound each chunk. Never split an indivisible critical simulation tick or expose partially constructed objects.
