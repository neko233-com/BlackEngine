## ADDED Requirements

### Requirement: Linked transport
The Windows debugger SHALL suspend both linked clients at the same confirmed network tick without saving or advancing on hold, enable exactly one additional tick per accepted step and resume without catch-up.

#### Scenario: Inspect poses
- **WHEN** an author pauses frame or state play
- **THEN** finish an outstanding tick, confirm matching held ticks on both clients and keep the local session alive without ticking gameplay or effects

#### Scenario: Step and continue
- **WHEN** a user steps a held pair and then resumes
- **THEN** both clients confirm the next tick before the editor reports the new pause and ordinary ordered playback can continue

#### Scenario: Invalid control
- **WHEN** a paused room loses a peer or a client sends a forged hold from P2 or a wrong tick
- **THEN** disconnect or reject as appropriate without producing a phantom frame or an offline save

#### Scenario: Detect divergent views
- **WHEN** the seats confirm the same held tick
- **THEN** compare their pose and optional particle fingerprints before releasing queued steps and show both measurements on divergence
- **AND** keep the first divergent tick paused for inspection without silently draining the remaining queue
