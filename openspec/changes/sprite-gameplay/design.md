## Context

Official demo2d gameplay projects use 16 × 16 atlases of 32 px tiles. The BE2 scene remains for graph tools only.

## Decisions

Use the manifest template plus the validated gameplay entry to identify sprite mode. Display only the known local PNGs with a read-only tile cursor. Never resolve paths from untrusted graph contents. A preview picture is static and explicitly labelled. F5 and Live remain deliberate project launches via the trusted engine.

## Risks / Trade-offs

Custom graph paths may differ; the inspector documents the official files rather than inferring arbitrary active bindings. GPU rendering in Play is verified separately by the engine. Stop controls only children in the Editor job.
