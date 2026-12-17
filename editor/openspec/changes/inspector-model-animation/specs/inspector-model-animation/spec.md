## ADDED Requirements

### Requirement: Independent model inspection
The editor SHALL offer read-only model inspection without changing gameplay or scene state.

#### Scenario: Cancel rotation
- **WHEN** a user cancels an orbit gesture
- **THEN** the original view and pixel hash are restored

#### Scenario: Invalid replacement
- **WHEN** a malformed model replaces a valid selection
- **THEN** the previous pixels are cleared and an error is displayed

### Requirement: Root clip playback
The editor SHALL sample a matching fixed-time root clip independently of the game.

#### Scenario: Seek a key
- **WHEN** the user seeks a key on the timeline
- **THEN** the preview and diagnostic record describe the same transform
