## ADDED Requirements

### Requirement: Sync and async asset loading
The asset manager SHALL keep synchronous load APIs and expose host-driven asynchronous requests with priority, per-path dedupe, explicit completion/failure/cancellation and O(1) path indexing.

#### Scenario: Async request lifecycle
- **WHEN** a host queues async requests for multiple paths
- **THEN** the highest-priority then lowest-id request is returned first, duplicate queued paths share one request, cached paths complete immediately with an acquired reference, and cancel/fail/complete update state and events explicitly

#### Scenario: Web cache is async-first
- **WHEN** web code calls load for a missing or expired path
- **THEN** load returns a Promise and concurrent loads of the same path share one fetch; getSync returns only cached bytes or null and never performs I/O

### Requirement: Watched content hot refresh
Watched asset content SHALL refresh in place when its content hash changes, preserving handles and references and exposing generations/events; metadata-only touches and failed refreshes SHALL keep existing content.

#### Scenario: Replaced PNG mid-run
- **WHEN** a watched asset's stamps and content hash change
- **THEN** poll/refresh reports change, updates cached bytes/content, increments generation/reload counts and notifies listeners without changing handle ids

#### Scenario: Texture store hot swap
- **WHEN** `tex_poll` reports changed or reappeared content for a watched texture
- **THEN** the texture entry re-encodes pixels in place while preserving its handle and reference count; missing content marks the texture absent and touch-only changes keep pixels

#### Scenario: Web texture upload refresh
- **WHEN** the web player receives a newer texture payload or its opt-in asset watcher observes changed `base.betex` bytes
- **THEN** the new GPU texture is uploaded and published latest-wins, the previous texture is destroyed, failed uploads keep the old texture and increment rejected counts, and the canvas texture version advances

#### Scenario: Composed scenes render
- **WHEN** additive SceneStack slots are composed and passed to the software render pipeline
- **THEN** rendering is deterministic for the same slots, unloading an addon changes the frame hash, and reloading restores it

#### Scenario: Same content or failed fetch
- **WHEN** only metadata changes or a refresh fetch fails
- **THEN** content remains usable, generation does not increment for equal content, and errors are counted without dropping the previous cache entry

### Requirement: Optional additive scenes and partitions
The engine SHALL provide an opt-in scene stack that loads multiple additive scenes simultaneously with optional groups, active/byte budgets, sync/async loading, stable ordered composition and refresh rollback; large-world chunk streaming SHALL remain an optional WorldStream module.

#### Scenario: Additive scenes and optional group
- **WHEN** base, chunk and disabled DLC slots are added and the DLC group is enabled and loaded
- **THEN** compose returns entities from enabled loaded slots in stable order, disabling the group unloads its loaded slots, and budgets reject excess active scenes or bytes without partial state

#### Scenario: Scene content refresh
- **WHEN** a loaded slot receives changed scene content within budget
- **THEN** slot identity is preserved, generation/reload/version counters increment and compose reflects the new entities; over-budget refresh keeps old content and reports budget error