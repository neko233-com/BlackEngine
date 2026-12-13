## ADDED Requirements
### Requirement: Default two by three workspace
Fresh projects SHALL show the Scene above the Game alongside Hierarchy, Project and Inspector without launching any gameplay. Layout slots shall preserve topology and allow switching to the legacy tabbed layout.
#### Scenario: Play while inspecting
- **WHEN** the editor docks the two native players and an author interacts with Scene
- **THEN** both players remain docked below Scene unless maximized away, while input, previews and changes remain local to the selected view
#### Scenario: Small window
- **WHEN** there is insufficient room for three independent full-height columns
- **THEN** stack Hierarchy and Project, keeping the inspector and two viewports accessible

### Requirement: Per-seat controls
The editor SHALL expose independent scale, keyboard, playback mute and presentation statistics using real player state.
#### Scenario: Toggle and resize
- **WHEN** the author scales a seat or toggles input or audio
- **THEN** the chosen seat changes without altering the other seat's playback or project files
#### Scenario: Metrics
- **WHEN** Stats is enabled
- **THEN** show the native presentation counters and client dimensions without estimating GPU time

### Requirement: Compact bilingual controls
The Editor SHALL use concise English and Chinese action labels and status messages, preserving shortcut names, warnings and actionable failure reasons.
#### Scenario: Narrow project dock
- **WHEN** the dock cannot display icons with complete tab titles
- **THEN** prioritize tab names and keep Agent actions separate from the tabs
