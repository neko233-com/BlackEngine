## ADDED Requirements
### Requirement: Generic cooperative CPU scheduling
The engine SHALL schedule finite ranges and open continuations over multiple frames using host time and a maximum slice count.

#### Scenario: Deadline
- **WHEN** the host reaches the deadline or exhausts its slice count
- **THEN** no further slice starts until a newer frame begins

#### Scenario: Fair execution
- **WHEN** a low priority task waits behind repeatedly replenished work
- **THEN** its effective priority increases until it can run

#### Scenario: Cancellation and reuse
- **WHEN** a paused or active job is cancelled and its slot reused
- **THEN** an old id cannot advance the replacement

### Requirement: Incremental non-asset work
The engine SHALL support bounded path expansion and reconstruction without a file loader.

#### Scenario: Multi-frame path
- **WHEN** the shortest path requires more operations than the current budget
- **THEN** subsequent frames continue from the previous frontier and expose the path only at completion
