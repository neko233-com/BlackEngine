## ADDED Requirements
### Requirement: Real player workload
A performance probe SHALL exercise live game simulation, input and GPU drawing on the real player without lowering resolution or substituting a mock renderer.
#### Scenario: Two official templates
- **WHEN** a developer runs the smoke workload for both GPU projects
- **THEN** each report identifies its workload, device and actual drawable, provides post-warmup frame samples, records memory measurements, and retains rendered evidence
### Requirement: Reproducible frame checks
The analyzer SHALL validate measured data and report timing percentiles, frame budget misses and memory change without conflating different measures.
#### Scenario: Missing or misleading evidence
- **WHEN** the analyzer encounters an invalid duration, sample count, missing image or unsupported report
- **THEN** reject the report rather than publishing a successful summary
### Requirement: Equivalent gameplay
Shared frame optimizations MUST preserve each tested simulation state transition, presentation pose and submitted 2D batch.
#### Scenario: Repeat controlled input
- **WHEN** a fixed input sequence runs before and after optimization
- **THEN** identical workloads yield identical per-frame output bytes and the benchmark separates allocations from timings
