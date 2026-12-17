# Design

## Context

`packages/spine43` resolves directly to `src/lib/spine43.wang`. The established JSON reader preserves decimals on both backends. It must limit work before recursive descent and before sorting, allocating or sampling untrusted data.

## Decisions

- Share the parser with the trusted entry. Limit bytes, nesting, node counts, object width, numeric tokens, hierarchy, channels and frames on the bounded path; reject path-like JSON keys that would change lookup semantics. Avoid unbounded angle normalization.
- Mark bounded skeletons as setup-relative. Preserve raw keys for round trips, limit effective keyed scales before sampling, blend only keyed channels after their start time, and rotate each local axis by its own shear angle. Keep absolute local keys and legacy matrices for trusted projects.
- Read one ordinary straight-alpha PNG page by simple filename. Parse modern and legacy geometry without guessing unsupported packing. The host owns containment, file limits, PNG decoding and matching the actual texture dimensions.
- Resolve slot attachments and named atlas rectangles separately. Transform center and two half-axis vectors by bone world matrices. Keep Spine world Y-up and page pixel Y-down; no camera assumptions. Reject missing data rather than returning partial geometry.
- One writer for the engine library, tests/spine_atlas.test.wang, docs/spine43.md and this change. Integration and the shared interface lock belong to the coordinator.

## Risks

Limits intentionally exclude some exports. Synthetic atlas rendering is not a textured GPU test. Compare positive and negative fixtures on interpreter and native separately.
