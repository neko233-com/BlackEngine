## Context

Authoring uses a flat, ordered array of stable IDs. The engine compiles primitive-only standalone scenes into Wang constants, while project scenes, GLB imports and live updates already use a common BE2 cooker.

## Goals / Non-Goals

Support deterministic nested TRS authoring without changing BE2 or mutating source files. This is not a runtime hierarchy API, skinning, GLB node import or general affine decomposition.

## Decisions

Keep the open ancestor path (root depth zero through depth 32) in the validated reader. Non-null parent must reference the active branch, giving a bounded preorder traversal. Check every local and world transform. Multiply scale component-wise and compose yaw before separating GLB and primitive batches. Apply translation as parent position plus parent-yaw rotation of parent-scaled local coordinates (+X turns towards −Z). Only explicitly flattened reader output drops parent keys. Use the BE2 path for linked standalone primitive scenes too, so generated constants cannot omit ancestry.

## Risks / Trade-offs

Require exact X=Z on every local parent scale to avoid shear. Reject spin on either endpoint and mismatched actors because a BE2 vertex can carry only one pivot and one actor. This limits authoring but avoids divergent viewer and player motion. Reject out-of-bounds composed transforms before opening a temporary mesh. Existing cache recipes include reader and cooker digests.
