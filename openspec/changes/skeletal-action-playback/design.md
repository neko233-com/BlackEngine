## Context

FbxRig already composes local TRS and publishes a reusable matrix palette. ActionTiming pins clip phase to contacts. The separate Animator module currently fails strict ownership checking.

## Goals / Non-Goals

Animate a rigid shoulder, elbow and wrist on the original 3D character. Keep all hit decisions inside Combat. General retargeting, soft body deformation and an editor timeline are outside this increment.

## Decisions

Use FbxRig for authored joint channels and RigPlayback for interruptible fades. Capture local rotations before composing parents. ChronoArena maps the accepted action to a clip, passes its sampled seconds separately from world ticks and consumes the existing notification. Color and shadow share the same posed vertices.

## Risks / Trade-offs

Constrain attack blend length by the first strike. Check hit stop including its last input tick, rapid interruption, reset, key and pad mapping, and historical replay separately.
