## ADDED Requirements

### Requirement: Encode and validate bounded cluster pages

The streaming module SHALL group mesh clusters into pages and round-trip each page through a bounded binary container.

#### Scenario: Page round trip and corruption

- **WHEN** a page from a built hierarchy is encoded and decoded
- **THEN** the decoded page id, cluster records, triangle values and byte length match the source, and bad magic, version, truncation or invalid record fields are rejected

### Requirement: Stream pages transactionally within budgets

The streamer SHALL load and evict pages using a host `PageSource` without committing partial results on failure.

#### Scenario: Eviction, reuse and failure rollback

- **WHEN** a step requests pages beyond residency, later requests a different working set, or a source returns a short page
- **THEN** successful steps load/evict within byte and count limits, repeated requests hit resident pages, and a failed step keeps the previous resident set, used bytes and counters unchanged

### Requirement: Occlusion culling stays conservative

The occlusion buffer SHALL cull a cluster only when the projected rectangle is fully covered by strictly closer depth values.

#### Scenario: Covered, uncovered and partially covered clusters

- **WHEN** a cluster behind a full-depth occluder is selected, then the occluder is removed or only covers part of the screen rectangle
- **THEN** the fully covered cluster is culled while the uncovered and partially covered cases remain visible
