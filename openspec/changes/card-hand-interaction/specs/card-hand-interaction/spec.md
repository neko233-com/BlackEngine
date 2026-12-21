## ADDED Requirements

### Requirement: Deterministic card selection and play
The CardBattle template SHALL select the frontmost visible card in its fan and allow a captured pointer to play it into a free lane when energy permits.

#### Scenario: Overlap and drop
- **WHEN** a player presses at an overlap and releases on an affordable empty lane
- **THEN** only the top card moves to the lane, its cost is charged once and remaining cards reflow in order

#### Scenario: Rejected play
- **WHEN** a drag is cancelled, leaves the lanes, lacks energy or targets an occupied lane
- **THEN** the board and energy remain unchanged and capture ends

#### Scenario: Pointer ownership
- **WHEN** another pointer sends a move or release during a drag
- **THEN** the original drag remains in control

#### Scenario: Preview before selection
- **WHEN** a free pointer moves over a card
- **THEN** that card is raised above its neighbours and remains selectable in the enlarged area

### Requirement: Rendered interaction evidence
The template SHALL provide repeatable portrait preview frames from the same input path.

#### Scenario: Playback
- **WHEN** a deterministic drag and play are replayed
- **THEN** the preview shows a moving card, its target and the committed lane with a smaller hand

#### Scenario: Comparing card faces
- **WHEN** the user requests the classic renderer instead of the illustrated deck
- **THEN** both renders use identical pointer events, viewport, slot positions and card values and write distinct paths
