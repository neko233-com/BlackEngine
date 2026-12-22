## Context

The existing FBX viewer renders imported actors independently from combat. The old arm preview builds three joints in code. The default action map, GUID-backed timing asset and world step already decide the outcome of each press.

## Goals / Non-Goals

Use those accepted outcomes to drive one self-contained GLB character on the ordinary player route and in a bounded HD rehearsal. Keep the historical tape deterministic. No external assets, backend switch, online delivery or multi-rate matrix.

## Decisions

1. Make mutation local to Wang owners. Preserve detached public snapshots where a caller can retain a result. Keep hot sampling in actor-local storage.
2. Decode validated node, skin, index, vertex and track arrays in wang-gltf. Evaluate node-local TRS, then parents, then joint world times inverse bind. Supply skinning matrices in model space, applying the game placement once. Keep the shared asset independent of any actor's playhead.
3. Use Animator for transitions and the action timing functions for contact phases. Capture the current local pose when interrupting a transition. Sample unkeyed channels from rest. No events from a render pass or a stopped world tick.
4. Validate import with positive and negative fixtures, an independent CPU vertex reference and isolated HD GPU controls. Verify historical inputs separately.
5. Resolve the character from the existing WAL1 index and verify its bytes. The asset inspector and player share CPU preparation of the bind pose, joint batches and PNG texture data. The game additionally requires unambiguous clips and weapon sockets.
6. Validate active material uniforms before GPU upload. Stage each actor once and reuse its local palette for shadow and surface draws. Keep buffers owned by the creating context. Separate timed frames from diagnostic readback.
7. Determine contact with the same integer reach test for animation and combat. Keep each actor's hit cue independent. Start live accumulation after the initial snapshot, retain the fractional tick and discard only complete excess steps. Preserve historical replay timing.

## Risks / Trade-offs

Content can contain incompatible mappings, discontinuous keys and invalid indices. Fail loading explicitly. Distinguish support for this character profile from all glTF extensions. A software frame measurement cannot establish physical input or display latency.
