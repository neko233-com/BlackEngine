## Design

The existing editor command dispatcher keeps project and sandbox checks. Preview and apply share one transformation of a game settings document or a node selected by stable ID. Both compare the supplied revision with the complete document. Preview validates the candidate without saving and rechecks the disk baseline. Patch retains the existing lock, stale check, atomic write and readback. The preview is a prediction, not a reservation.

## Scene queries

Inspect a checked scene with `--query` and optional `--limit`, `--offset` and `--expect`. Compare lowercase decoded names and mesh strings to the literal query. Count matching rows once in source order. Preserve source integer tokens for IDs and parents and emit at most 100 matching rows, defaulting to 25. Limit the response size by record count while retaining existing whole-project validation. A stale pinned page reports the same revision conflict as edits.

## Verification

Test the transformation in VM and native, then drive the production command on a temporary project. Compare original and predicted file hashes, selected and untouched nodes, stale and malformed edits. Never launch a window.
