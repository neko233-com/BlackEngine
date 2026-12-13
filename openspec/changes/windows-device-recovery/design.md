## Context
The HWND, simulation, input and hot-update generations outlive a device. GPU handles do not.

## Goals / Non-Goals
Rebuild only the presentation layer. No driver reset, WGL fallback, or disk rescan.

## Decisions
Stable IDs index immutable upload copies, including staged resources. Discard old swapchain before recreating it. On confirmed removal retry only the failed GPU operation, not the whole frame. A second failure or more than two recoveries within 30 seconds is fatal.

## Risks / Trade-offs
Bound CPU residency using the current cook limits and explicit drops. Synchronous rebuild can stall one frame. A private probe removes its own device; this does not simulate every driver fault.
