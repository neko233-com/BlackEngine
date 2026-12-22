## ADDED Requirements
### Requirement: Separate a playable card from its unit
A card SHALL leave the curved hand on a legal drop and create a new board unit with distinct identity, stats and targeting.

#### Scenario: Return a dragged card
- **WHEN** the player cancels a drag, loses focus or releases outside the play area
- **THEN** the fan SHALL close without spending mana or creating a unit

#### Scenario: Interrupt a pointer transaction
- **WHEN** capture is lost before the release event or a second press arrives during a drag
- **THEN** the following release SHALL NOT play a card or attack
- **AND** a fresh press and release SHALL be accepted

#### Scenario: Continue from a raised card
- **WHEN** a card is raised by pointer hover and the player uses the keyboard
- **THEN** left and right SHALL navigate relative to that card and Space SHALL preview that same card
- **AND** cancelling the preview SHALL preserve the original game state

#### Scenario: Attack after a summon
- **WHEN** the player summons and attacks by dragging a ready unit onto a target
- **THEN** the card SHALL remain spent and the board SHALL apply simultaneous damage and remove defeated units
- **AND** that unit SHALL NOT attack again until the next turn

#### Scenario: Move the formation during a drag
- **WHEN** a second card is pulled clear of the fan and moved over a legal insertion position
- **THEN** the remaining hand closes and the board previews the insertion without spending the card
- **AND** existing units ease to the selected side and retain their positions on release or cancellation before settling

#### Scenario: Pick a moving unit
- **WHEN** the summoned card is still retracting or the unit is moving toward its final slot
- **THEN** the card cannot attack, and the visible unit can be selected only inside its current scaled ellipse

#### Scenario: Play from the keyboard
- **WHEN** a player selects a card or a ready unit and presses Space
- **THEN** the table SHALL preview placement or targeting without changing the match until a separate confirmation
- **AND** an unmatched pointer release, Enter or focus loss SHALL NOT commit the preview

#### Scenario: Inspect and tilt a card
- **WHEN** the player opens a hand card with I or secondary click and moves the pointer
- **THEN** layers SHALL react to the viewing angle while the table clock and match stay paused
- **AND** the entire dismissal gesture SHALL be consumed before gameplay resumes

### Requirement: Confine animated finishes to cards
The front of each hand card SHALL render parallax, two particle depths and an angle-dependent foil reflection without changing gameplay, picking geometry, jewel numbers, card backs or board unit appearance.

#### Scenario: Sweep once on pickup
- **WHEN** a card rises or is picked up and moves for several frames
- **THEN** the reflection SHALL traverse the painting once per transition without restarting on every motion
- **AND** settled idle effects SHALL repeat after six seconds
