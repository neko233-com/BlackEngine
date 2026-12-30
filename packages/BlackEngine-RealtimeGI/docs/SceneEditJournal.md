# Fixed-lattice owner-mediated scene edit journal

`RealtimeGiSceneTile.CreateJournalOwner(side, slots)` is an explicit alternative to the existing `IndexedOwner` whole-source refresh. Side 2–4, 1–128 stable entity slots, initial Scene order and IDs exactly 1..N. The input Scene is expressed in the normalized fixed tile-local lattice relative to the exact supplied signed anchor, with separate cache light authority. `Initialize` records one detached certified index row per initial entity and no caller Scene alias. `Edit` requires exact current cache/source revisions, a strictly advanced source revision, and an explicit slot. Replacement admits a one-entity Scene with ID exactly slot+1; explicit removal requires an occupied slot and an empty valid Scene. Camera moves and mixed edits are not admitted here.

This uses the original certified `BuildIndexRange` extraction and the same `SceneIndex.EmitTile`/`Volume.Triangle` emission as the whole-snapshot path. Per-entity Q8 rows are owner-private scalar lists, with existing row geometry and CSR order unchanged. Bound each row to 1,024 triangles/8,192 references and the journal aggregate to caller caps no greater than 8,192 triangles/65,536 references. The dense fixed ordinal membership matrix has at most 64×128 entries; per-tile count/sample totals permit preflight without retransforming other entities. Only the edited row is admitted from source. All at most 64 tile metadata rows compare old/new exact ordered Q8 material/vertices, no hash-only or caller-provided dirty list. A dirty tile walks bounded membership slots in original ordinal order, and emits only its member triangles, preserving overlap ordering. This is not O(1) total work or a spatially unlimited world index.

The candidate packed row is explicitly copied into separate pending storage, then into the existing committed private row after all-or-none cache publication. `CopiedScalars` is the total scalar elements in these two copies of Q/offset/reference lists (not total allocation or bytes traffic); removal copies zero packed elements and initial preparation uses fresh rows. No new Rc/list retirement or borrowed source alias is relied on. Per-row/total logical bounds and explicit work admission are checked before cache effects; no general allocator behavior/OOM recovery or zero-copy claim. On stale, wrong slot, invalid shape, aggregate capacity, dirty/work budget, or refused stage/commit, existing active row/cache remains unchanged. If changed source geometry rasterizes exactly to existing bytes (e.g. a hidden earlier overlapping material), cache revision/packet remains unchanged but admitted source revision and private row advance. No-op exact row also advances source revision with zero bakes; removal/reinsertion uses stable slot ordinal.

Actual on official Wang1.0.11 Mac ARM64 CWANG=0 compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`: new two cases strict748/22 zero; original SceneIndex, IndexedOwner and IndexedCamera two each, all **8/8 in each Source/WBC/native**, zero failure/skips/unsupported. Old shared extraction/emission behavior covered by the unchanged six tests. The same independent 64-prop initial/moved BGI1 digests from `IndexedCrowd.md` match all 16,512 bytes; new journal versus freshly scanned index also compares every byte. Hidden lower material change keeps packet/revision; removing upper slot reveals newly committed lower; reinserting upper restores exact original packet. Wrong ID, stale revisions, cap, dirty count, triangle/sample budgets, no-op and removing an absent row are covered. Only successful source revision advances. No physical renderer, GPU, camera journal or complete large-world parity is claimed.

## Tiny host-only measurement

The native `JournalCrowdBench.wang` uses the same 64-prop fixture and eight alternating moves. Caller source construction/edit, initial creation, exact complete packet comparisons and independent digest validation are outside timers. Both paths bake exactly 16 tiles, 1,536 triangle references and conservative 4,608 sample bound total. The original `IndexedOwner.Refresh` scans all64 each move; new owner admits only 1 edited entity each move and copies 306 packed list scalars per move.

| Eight moves | Whole-source Refresh | Edit journal |
|---|---:|---:|
| Source entity scans/admissions | 512 | 8 |
| Explicit changed-row packed scalar copies | not comparable | 2,448 |
| Timed host update | 12,744 µs | 2,713 µs |

This one small observation was about 4.70× faster / 78.7% lower host-update time, with identical geometry/field bytes in this exact fixture. It does not establish FPS, allocator-retention or throughput guarantees, or complex arbitrary geometry scaling. Existing caller-owned Scene direct mutations are not automatically forwarded: the journal must receive each explicit owner-mediated edit.

```sh
wang check tests/RealtimeGiJournal.test.wang --ownership --json
wang test tests/RealtimeGiJournal.test.wang --strict -j 1
wang test tests/RealtimeGiJournal.test.wang --strict --wbc -j 1
wang test tests/RealtimeGiJournal.test.wang --strict --native -j 1
wang build packages/BlackEngine-RealtimeGI/scripts/JournalCrowdBench.wang --target native --no-plugins -o <owned-output>
```
