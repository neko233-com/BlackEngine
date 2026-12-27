## Context
A truthful lane description must be backed by a host executor. GPU drawables belong to the render owner. Gameplay and asset tasks must not mutate it.

## Decisions
Use a persistent native game thread and a synchronous completion boundary for the current frame. The owner may acquire a drawable in parallel. Keep one frame in flight, so a slow simulation cannot accumulate stale inputs. Independent immutable asset jobs use bounded workers. Charge outstanding speculation against both the cache and worker slots. Discard or drain results on memory pressure. Browser code yields to the event loop and never blocks on a thread.

## Risks
A slow individual game step can still delay encoding. An in-progress upload cannot be preempted. Host tests must measure actual execution and shutdown independently of the logical lane model.
