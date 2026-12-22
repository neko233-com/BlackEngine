## ADDED Requirements

### Requirement: Resume a collection on request
The collection SHALL persist stable item positions, focus, balance and transaction counts only after an explicit save action. The initial deal SHALL remain available without reading a save.

#### Scenario: A new window resumes a turn
- **WHEN** a player spends a hand card, buys a card, equips it, saves and loads from a new window
- **THEN** all slots and counts SHALL match the saved collection
- **AND** playing the equipped card SHALL produce the same balance, focus and remaining cards as uninterrupted play

#### Scenario: A record cannot be read
- **WHEN** an explicit load encounters missing, corrupted or incompatible data
- **THEN** the current collection and the file SHALL remain unchanged and the player SHALL see the failure

#### Scenario: A control is unavailable
- **WHEN** the user presses a shortcut during a drag, inspection, resize or focus transition
- **THEN** the gesture SHALL NOT load, save or schedule a later transaction through a held key
