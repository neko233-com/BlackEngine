## Context
Use a fixed data path and bounded integer table instead of compiling arbitrary text from Inspector fields. The tool emits source, never executes the component, and cannot certify arbitrary user scripts safe.

## Goals / Non-Goals
Make the editable prefab authoritative across isolated staging and project snapshots, without affecting unmodified demos. This is a 2D damage presenter, not general dynamic loading or runtime code delivery.

## Decisions
The component API owns its pool, hit, tick and emit functions. Generated Binding owns the pool and forwards calls. Resolve node activity through read-scene including parents. Require a single project source file by exact basename. Changes to creation parameters must invalidate reload compatibility because restoring a pool snapshot would reapply old settings; implementation-only changes retain the ordinary shape rules.

## Risks / Trade-offs
The generated project adapter is a seed for direct Wang checks. It is not edited by the Inspector, and a raw Wang invocation does not stage assets. Rebuild or relaunch with the project player for prefab changes. Do not forward editor hooks or modify the source directory.
