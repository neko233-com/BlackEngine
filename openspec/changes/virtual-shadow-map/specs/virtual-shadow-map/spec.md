## ADDED Requirements

### Requirement: Bounded VSM page planning

The planner SHALL validate config and requests, then plan hits, allocations, LRU evictions and rejections deterministically within physical page slots.

#### Scenario: Over-budget and changing working sets

- **WHEN** four active pages compete for three physical slots, then the working set changes and later fills all slots
- **THEN** the lowest-priority page is rejected, repeated pages hit, unused resident pages are evicted by least recent use, and new pages are rejected rather than evicting pages needed this frame

### Requirement: Invalid work preserves cache state

Invalid configuration, non-increasing frames or bad page requests SHALL fail without mutating resident pages or counters.

#### Scenario: Bad level or frame

- **WHEN** a request uses an out-of-range clipmap level or frame does not increase
- **THEN** planning fails with an error and the next valid frame still runs from the unchanged cache state
