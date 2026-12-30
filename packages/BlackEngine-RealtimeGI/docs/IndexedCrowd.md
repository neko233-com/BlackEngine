# Indexed scene 64-prop bounded work witness

This fixture uses the current fixed-lattice IndexedOwner on a 2×2×2 tile volume with 64 distinct certified half-cell cube props (8 in each tile), no active Scene lights, one explicit movement from tile0 to a vacant cell in tile1. It is synthetic own geometry, not GPU, visible rendering or a production workload. The old and moved BGI1 16³ volume (16,512 bytes) are checked against an independent Python exact occupancy/material oracle. The incremental moved packet and fresh full-bake moved packet also compare every byte; identical resnapshot requires zero dirty tiles/references/sample work and preserves the current packet/revision.

Official Wang1.0.11 Mac ARM64, compiler SHA256 `da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`, CWANG=0, strict zero (704 functions/22 modules). Actual one case passes each Source/WBC/native, no skips/failure/unsupported. Independently expected and actual matching raw BGI1 digests:

- Initial: `74d6a8f88c3c019a9c30bc7079a6ce8f96a3b1b7bdf863ee8e19fcec2f961e0c`.
- Moved: `96c6b2691c237972eb22bf47ff01923833db29ebf38974264b1873fd0b02964c`.

| Eight alternating native moves | Dirty Refresh | Fresh Initialize |
|---|---:|---:|
| Tiles baked | 16 | 64 |
| Triangle references | 1,536 | 6,144 |
| Conservative sample bound | 4,608 | 18,432 |
| Host time (one local observation) | 11,642 µs | 16,484 µs |

The dirty path reduced this fixture's total timed host work by about 29%; each path still scans all 64 entities and builds its candidate source index. Timing order alternates, owner construction and post-update packet comparison occur outside the timers. This is one small observed host measurement, not a speed guarantee, FPS, large scene, hardware, or scalability threshold. It supports exploring a separately proven owner-mediated edit journal to avoid unnecessary source geometry transformation, rather than claiming present update cost is proportional only to changed objects.

```sh
wang check tests/RealtimeGiIndexedCrowd.test.wang --ownership --json
wang test tests/RealtimeGiIndexedCrowd.test.wang --strict -j 1
wang test tests/RealtimeGiIndexedCrowd.test.wang --strict --wbc -j 1
wang test tests/RealtimeGiIndexedCrowd.test.wang --strict --native -j 1
wang build packages/BlackEngine-RealtimeGI/scripts/IndexedCrowdBench.wang --target native --no-plugins -o <owned-output>
python3 packages/BlackEngine-RealtimeGI/scripts/IndexedCrowdReference.py
```

The Python oracle is developer-only and not a runtime dependency. Product geometry, raster and GPU code are unchanged by this benchmark/fixture.
