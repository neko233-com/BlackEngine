## ADDED Requirements
### Requirement: Compact native toolbar
The editor SHALL retain primary playback controls while secondary actions remain reachable in menus.
#### Scenario: No project toolbar
- **WHEN** an unextended project opens
- **THEN** no maintenance or live text button occupies the main or Scene tab strips and File, Edit, Assets and Tools expose the corresponding commands
#### Scenario: Project views
- **WHEN** a project contributes view-specific actions
- **THEN** Scene and Game use available space without overlapping built-ins
