## Context
The optional native gameplay snapshot ABI already serves Windows/Web previews. Android releases must not add executable downloads.

## Goals / Non-Goals
Test 2D and 3D real GPU Android players under unique disposable IDs with two native modules in the signed APK. No APK replacement during the session. No arbitrary imports, URL code, new global switch or service.

## Decisions
- Only allow an explicit low-level probe with a private output path and package ID, no release key, updates or bundle. Build the second .so from a trusted alternate staged Wang entry with the same schema. Probe hooks are included only in temporary generated C++ for this one invocation.
- Route every gameplay call through the owning module. Serialization uses the bounded BEGameSnapshot/Restore ABI; validate candidate using a zero-tick vector and sprite batch when relevant. Exercise canonical state equality before running any candidate frames. Keep the original alive on failure. Exercise changed score output, reject corruption, then switch back.

## Risks / Trade-offs
This requires precompilation and is not post-install code delivery. Android ABI execution evidence is MuMu x86_64 only.
