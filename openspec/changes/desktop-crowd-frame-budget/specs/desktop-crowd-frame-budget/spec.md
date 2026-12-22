## ADDED Requirements

### Requirement: Crowd rendering
The engine SHALL support exact indexed instancing and a measured multi-character workload in two independent consumers.

#### Scenario: Exact geometry
- **WHEN** indexed rendering is enabled
- **THEN** the packed attributes and winding of every source triangle remain intact

#### Scenario: Visible crowd
- **WHEN** the benchmark reports an actor count
- **THEN** readback confirms visible actors and the run identifies any reduction in detail

### Requirement: Performance attribution
Performance reporting SHALL distinguish CPU work, GPU completion and presentation waits.

#### Scenario: Unsupported GPU timer
- **WHEN** timer queries are unavailable
- **THEN** the benchmark states the limitation and labels synchronization measurements as wall time
