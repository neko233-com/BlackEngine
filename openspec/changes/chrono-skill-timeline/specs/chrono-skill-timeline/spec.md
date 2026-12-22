## ADDED Requirements

### Requirement: Author the chain in one revision
The player SHALL consume a validated skill timeline from the existing PlayerStrike GUID. Older versions SHALL remain readable.

#### Scenario: Bad revision
- **WHEN** an interval cannot end on a pulse, a notify arrives after the first hit, a cancel overlaps active damage or the parry window is invalid
- **THEN** the importer SHALL reject the batch before changing source or installed data

### Requirement: Trigger a finisher once per world step
The player SHALL buffer attacks into the inclusive cancel window and present an authored animation event once per action.

#### Scenario: Hit stop and local slowdown
- **WHEN** a player chains three attacks and the last attack has a periodic active interval
- **THEN** the simulation SHALL recheck every eligible target on each scheduled pulse
- **AND** a held world step SHALL repeat neither the damage nor the animation notification

### Requirement: Deflect and counterattack
An active parry SHALL block the incoming hit and open a bounded riposte opportunity.

#### Scenario: Time the parry
- **WHEN** an enemy burst connects during the parry window
- **THEN** the defender SHALL take no damage and a buffered attack SHALL enter the riposte branch
- **AND** an expired parry SHALL allow damage
