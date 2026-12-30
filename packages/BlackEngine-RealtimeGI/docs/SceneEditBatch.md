# Bounded fixed-lattice scene edit batch

`JournalOwner.EditBatch(scene, slots, removeFlags, expectedCacheRevision, expectedSourceRevision, nextSourceRevision, maxDirty, maxTriangles, maxSamples)` extends the exact previously qualified [fixed-lattice SceneEditJournal](SceneEditJournal.md) with **one** all-or-none owner-mediated edit transaction. Batch count 1–16 unique stable slots, `removeFlags` exact 0/1 with identical length; removal requires an existing slot and consumes no replacement entity. Remaining replacement Scene entities occur in request order and must have exact `id=slot+1`. Requested slot order does not become overlap ordering: existing stable ascending slot ordinal remains the sole material-emission order. Exact current revisions, advancing source revision, bounded existing certified normalized lattice and separate light authority required. No camera move, arbitrary world transform, source alias or caller dirty list is admitted.

All slots/identity/duplicate/removal inputs are checked before candidate geometry. Subtract all prior edited rows from aggregate triangle/reference counts before admitting replacements, allowing explicit removals to fund insertions, without changing the prior source. Candidate rows use the existing certified `BuildIndexRange`, per-row1024/8192 and aggregate8192/65536 caps. Inspect only changed entity source geometry and bounded tile metadata (up to64 tiles ×16 edits); exact Q8/ordered material comparison forms one dirty union and checked aggregate bake counts before copying to fixed private pending row storage or opening the cache transaction. The common tile emitter walks original stable slot membership; one dirty tile is staged at most once, with pending replacements/removals in effect only in scratch. After one successful `Cache.CommitDirty`, every edited private row and metadata updates, and one source revision advances; identical final bytes preserve cache revision/packet. Stale/duplicate/wrong slot, uncertified candidate, global capacity and dirty/triangle/sample budget refusal preserve active source and cache. Per existing single-edit scope, explicit packed scalar copies of only edited candidate rows, no zero-copy, OOM recovery or allocator-retention claim.

Actual official Wang1.0.11 Mac ARM64 CWANG=0 compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`; strict759 functions/22 modules zero. Two new batch cases and prior two single-journal cases each Source/WBC/native: **4/4 each**, no failure/skips/unsupported. The final test-only stronger bounds (same product source) passed the affected new2 again each3: admitted 16 exact unchanged rows reverse order, 16 entity admissions/4896 packed scalar copies, zero dirty/ref/sample work and exact packet retained; late aggregate triangle cap after valid first candidate leaves exact old source/cache revision and packet unchanged. Other controls include >16 refusal, duplicate slot, stale, wrong ordering, late uncertified geometry, per-update dirty/triangle/sample budgets, no-op, overlap ordering, removal/reinsert and exact source admission.

## Same 64 props, one paired move

Two distinct existing props move into vacant cells across the same two opposite tiles (one each direction). Independent `IndexedBatchReference.py`, relying on the existing independent crowd material/wire constants only, reconstructs the exact 16,512-byte BGI1 volume, 64 occupied cells, SHA256 `e3b3328c1bd4218844b44203f591b44b66a2a7e8027ac97a6dc4cc9c59afaaf8`. Batch result compares every byte to both two sequential owner-mediated edits and fresh entire snapshot, as well as this independent expected digest.

Eight alternating pairs on the same tiny native host, caller input construction and complete packet/digest checks outside timers:

| Eight paired moves | Single batch per pair | Two sequential edits per pair |
|---|---:|---:|
| Source entity admissions | 16 | 16 |
| Packed list scalar copies | 4,896 | 4,896 |
| Dirty tiles | 16 | 32 |
| Triangle refs | 1,536 | 3,072 |
| Conservative sample bound | 4,608 | 9,216 |
| Observed host update | 3,206 µs | 5,820 µs |

In this one observation, batch was about 1.82× faster / 44.9% lower host time with exact identical resulting field bytes for every pair. It halves repeated bake work when the two edits overlap in dirty coverage, not all scene costs. This is not an FPS, allocator, production throughput or larger arbitrary geometry guarantee. No GPU, physical renderer, external source or screen used.

```sh
wang check tests/RealtimeGiJournalBatch.test.wang --ownership --json
wang test tests/RealtimeGiJournalBatch.test.wang --strict -j 1
wang test tests/RealtimeGiJournalBatch.test.wang --strict --wbc -j 1
wang test tests/RealtimeGiJournalBatch.test.wang --strict --native -j 1
wang build packages/BlackEngine-RealtimeGI/scripts/JournalBatchBench.wang --target native --no-plugins -o <owned-output>
python3 packages/BlackEngine-RealtimeGI/scripts/IndexedBatchReference.py
```
