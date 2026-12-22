## Context

The original mesh has a chin and a separate neck. The jawline is not horizontal. Native desktop GL supports depth textures and skinned geometry.

## Goals / Non-Goals

The viewer should flatter the supplied model in motion and preserve a readable chin at portrait and full-body distances. Performance runs must be explicit.

## Decisions

- Give the main viewer one pose, one picker and one renderer without instance loops. Keep performance-only shader variants under packages/skinned-mesh/tests/CharacterCrowd.
- Compute a light-space depth pass from the same pose. Use face-local landmarks, view normals, outline and a warm two-band shadow to avoid a flat chin cutoff.
- Keep visual readbacks outside timing. Use fixed pose and distinct light directions to separate lighting from animation.

## Risks / Trade-offs

The face mask fits the supplied mesh. Shadow filtering, outline thickness and bias need native inspection.
