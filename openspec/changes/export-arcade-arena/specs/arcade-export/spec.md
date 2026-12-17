## ADDED Requirements

### Requirement: Opt-in playable arcade project
The generator SHALL support a separate arcade export without patching normal templates or existing games.
#### Scenario: Explicit opt-in
- **WHEN** the reviewed local Demo2D files are present and -Arcade is requested
- **THEN** generated projects include the new choices, active effect feedback and regular damage component
#### Scenario: Missing local sources
- **WHEN** local gameplay files are missing or unreviewed
- **THEN** arcade creation fails before publication and the ordinary pinned export still works
