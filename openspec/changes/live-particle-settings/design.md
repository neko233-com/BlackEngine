## Context
BPK3 transports speed and palette. Emitters were baked once.
## Goals / Non-Goals
Allow data-only changes. Never enable code stripped from the build or persist drafts back to source.
## Decisions
Use a versioned canonical header instead of a chunk per tiny edit. BEP4 keeps the BEP3 prefix and inserts ten little-endian int32s at offset 24. Compare effective settings before recreating an emitter. Resolve legacy catalogs against the binary's defaults. Prepare candidates before committing and release on failure.
Ownership: root owns publisher, Live, shared emitters, Win32 host, Apple export and integration. Parallel Windows lane owns updater/cache and installer scripts; Android owns Java/JNI; Web owns browser modules.
## Risks / Trade-offs
Old clients reject new headers. Separate release channels by capability; absent settings still emit BPK3. Apple export is not Metal device proof.
