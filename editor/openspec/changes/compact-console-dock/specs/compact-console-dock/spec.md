## ADDED Requirements

### Requirement: Responsive Console dock
The editor SHALL keep Console controls available and inside the translated panel at widths from 220 to 400 pixels with normal split-layout heights.

#### Scenario: Narrow dock
- **WHEN** the Console opens beside Game
- **THEN** search, severity counts, clear, collapse, error pause and end remain clickable without covering one another or the log rows

#### Scenario: Selection and resize
- **WHEN** the user selects a message and changes the panel width
- **THEN** the visible page and wrapped detail adapt to available space while the selected message remains unchanged
