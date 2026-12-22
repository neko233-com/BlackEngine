## ADDED Requirements

### Requirement: Graph compilation and editing
A Wang package SHALL validate a bounded data document with unique node IDs and compile each named Event through Spawn, Initialize, Update and Output in that order. Numeric edits MUST validate the complete candidate before returning it.

#### Scenario: Shared downstream stages
- **WHEN** two events enter different spawn nodes with a shared initialization and output
- **THEN** either event can be sent by name and produces its own declared count

#### Scenario: Invalid graph
- **WHEN** a proposed link forms a cycle, points at a missing stage or leaves an unreachable node
- **THEN** compilation fails and the last accepted document and active instance remain usable

### Requirement: Fixed tick playback
The runtime SHALL reuse the VFX1 burst queue for tick ordering, expiry and capacity. Given identical graphs and commands it MUST yield the same committed hash and billboard data at the same tick and presentation phase.

#### Scenario: Ordered admission
- **WHEN** events arrive out of order and exceed capacity
- **THEN** earlier events consume free slots first and an expired burst frees capacity before a new emission

#### Scenario: Read-only presentation
- **WHEN** the host samples an active graph at different interpolation phases
- **THEN** position, gravity, age-based color and diameter are observable in the packed output without changing the simulation hash or clock

#### Scenario: Invalid replacement
- **WHEN** a malformed replacement is submitted with live and pending bursts
- **THEN** a diagnostic is returned and future stepping matches an unchanged instance

### Requirement: Project graph transactions
The asset command SHALL resolve a regular project graph with the existing GUID policy, parse it as data, and inspect or preview a single integer node edit without changing any file. A commit MUST require explicit application and the prior SHA-256, revalidate before atomic replacement and preserve the graph GUID.

#### Scenario: Reproducible edit
- **WHEN** a valid graph edit is previewed and applied to the same original bytes
- **THEN** inspection of the result at the same seed, event and tick reproduces the predicted particle count and hash

#### Scenario: Rejected transaction
- **WHEN** the command encounters an invalid edit, linked input, path outside assets, malformed graph or conflicting SHA-256
- **THEN** it refuses the transaction without creating metadata or replacing any asset
