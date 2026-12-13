## ADDED Requirements
### Requirement: Numeric events
The helper SHALL accept signed int64 and optional leading sign with decimal digits only, and snapshot position at emission.
#### Scenario: Invalid content
- **WHEN** an overflow or markup arrives
- **THEN** no number is emitted
#### Scenario: Positive sign
- **WHEN** text explicitly includes a plus sign
- **THEN** the sign is part of the bounded batch
### Requirement: Layered hits
The component SHALL isolate pools, prefer explicit critical motion and group repeated hits by unit using simulation ticks.
#### Scenario: Repeated hits
- **WHEN** a unit takes hits no more than 18 ticks apart
- **THEN** cycle seven layers independently of other units and reset after a longer gap
#### Scenario: Explicit critical
- **WHEN** a critical event also requests a normal style
- **THEN** the critical motion wins without changing damage or score
