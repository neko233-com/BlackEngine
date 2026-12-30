---
name: blackengine-capture-tap
description: Integrate bounded owner-local game render-resource capture descriptors and ordered fence leases, without claiming actual GPU copy or OS capture.
---
# BlackEngine CaptureTap
Use the exact named `Graph` RenderGraph dependency and current lock. `AddCaptureCopy` inserts the side-effect read of a selected internal resource; `Resolve` and `Open` validate exact compiled plan slots, format and owner generation. Reserve cadence and staging descriptors, report actual submitted/completed terminal fences, take oldest ready lease and release only after detached copy. Stop/drain, never guess pending cancellation. Real renderer retains source independently. Run strict ownership and all three focused test modes; verify external immutable package authority before stable tag. See docs/RenderCaptureTap.md. No desktop or raw host access.

Development 0.2.0 adds `Session.ValidateLease(frame)` exact read-only private-row authority before a serial adapter copies and commits; `Release` uses the same predicate. A receipt by itself is not authority. Do not repin a stable consumer before actual installed-tag proof.

Development 0.2.1 adds exact read-only `Session.MatchesClock` against private StartUs and active/draining generation, required before adapter rebase. Cadence interval is not epoch authority.
