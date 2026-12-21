## Context

The four public library repositories publish v0.1.0 tags. Each declares the same tagged JSON dependency.

## Goals / Non-Goals

Exercise real library calls and a deterministic host input sequence in a console program. Rendering and hardware input remain outside this sample.

## Decisions

Use a per-encounter claimed flag and preflight stack room before inserting both cards. Advance Input with fixed 16 ms ticks. Only presentation samples depend on elapsed animation time. Use a local manifest and lock owned by the sample.

## Risks / Trade-offs

Strict ownership checking reports 11 upstream violations at the pinned revisions. Document this independently of VM, native test and AOT evidence. Leave dependencies unchanged until fixed releases are available.
