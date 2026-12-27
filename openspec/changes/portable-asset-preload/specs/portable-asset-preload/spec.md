## ADDED Requirements
### Requirement: Portable bounded dispatch
The engine SHALL coalesce duplicate asset keys, prioritize required requests, enforce worker and turn budgets, and reject stale completions.

#### Scenario: Saturated prefetch
- **WHEN** speculative native requests are queued and at least two lanes are configured
- **THEN** a lane remains available for a required request

#### Scenario: Cooperative host
- **WHEN** the host has no worker threads
- **THEN** it can claim at most one task per turn and can complete it asynchronously without blocking the owner

#### Scenario: Cancellation and retry
- **WHEN** a request is cancelled in flight and the key requested again
- **THEN** the late completion cannot publish into the new request

### Requirement: Reusable assets
The engine SHALL preserve manager path identities and allow an owner to evict unused resources under pressure.

#### Scenario: Revisit
- **WHEN** a prepared key is requested while resident
- **THEN** the owner can take the cached resource without a worker or a disk read

### Requirement: Native file loading
A task-capable host SHALL support asynchronous reads of bounded immutable files and return results only to the requesting owner.

#### Scenario: Replacement while reading
- **WHEN** the owner cancels a running read and requests the path again
- **THEN** the owner drains both tasks and receives only the replacement bytes
