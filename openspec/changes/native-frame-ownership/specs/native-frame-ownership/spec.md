## ADDED Requirements

### Requirement: Native execution ownership
An integrated iOS player SHALL isolate gameplay calls on an owned physical thread and consume output on the Metal owner after a completion barrier.

#### Scenario: Frame handoff
- **WHEN** the host advances a frame
- **THEN** calls preserve input order, and no renderer observes an incomplete draw list

### Requirement: Bounded speculative work
The asset scheduler SHALL count pending speculative preparations against the spare limit while allowing concurrent demand and prefetch.

#### Scenario: Cold menu
- **WHEN** demand preparation is running and unused spare capacity exists
- **THEN** speculative jobs may start before presentation and must not overfill spare capacity

### Requirement: Web player execution
The Web player SHALL run gameplay, render and update tasks on one event loop.

#### Scenario: Signed update
- **WHEN** a Web player schedules an update
- **THEN** identity and signature checks remain mandatory without a Web Worker
