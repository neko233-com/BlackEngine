## Decisions

Describe resources by logical name, format, size, import and export flags. One writer per version and explicit reads give deterministic edges. Compile declared outputs and side effects into a stable topological order. Alias compatible transient slots only when live ranges are disjoint. Reject broken graphs before replacing the last usable plan. The renderer supplies its pass implementation and owns physical handles.

The GPU path must report availability and delayed results separately. Pending, invalidated and inconclusive visibility draws conservatively. Record which samples passed without converting driver calls into GPU time. History belongs to a camera and resolution. Bad motion, disocclusion, resets and a changed camera invalidate history. Keep spatial-only output available.

Tidal Garden restricts its candidate to three active operations. Reef writes linear color with depth in alpha and a second motion target with projected previous depth. SpatialTemporal resolves into a third target. Display samples the result before exchanging its texture with an independently leased history slot. Only successful display and exchange permit history reuse. The proof surface has independent RGBA8 storage.

The static shelf produces the depth used for two shell proxies. Only two consecutive zero-sample results from matching object and view revisions suppress the material draw. Continue testing each proxy while its material is suppressed. Changing the view revision on orbit or resize invalidates old results.

## Validation

Use focused VM and native contracts for scheduling, rollback and failure handling. Keep the bounded GPU readback separate from compiler checks. Compare the same view with and without occlusion and recreate the same history before changing the motion input. Report pool storage independently of depth, proof surfaces and driver memory. Preserve the default pipeline and report unavailable hardware explicitly.
