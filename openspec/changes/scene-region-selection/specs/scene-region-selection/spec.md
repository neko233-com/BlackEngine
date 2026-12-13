## ADDED Requirements

### Requirement: Reversible marquee
The Scene view SHALL select visible, pickable geometry using a clipped rectangular drag without changing authored content or undo history.

#### Scenario: Select geometry
- **WHEN** the user drags at least four pixels along either axis from blank space using a transform tool and releases
- **THEN** show the marquee during the gesture, then select IDs contributing pixels to the rectangle in either projection and either drag direction

#### Scenario: Extend or remove
- **WHEN** Shift, Ctrl or both are held at the beginning
- **THEN** add, toggle or subtract hits from the starting selection respectively

#### Scenario: Cancel or interrupt
- **WHEN** Escape, lost capture, blur, resize or an invalid GPU read interrupts the gesture
- **THEN** restore the starting selection, discard the overlay and release only capture owned by this window

#### Scenario: Camera and handles
- **WHEN** Q, Alt navigation, middle drag, right fly or a transform handle owns the gesture
- **THEN** ordinary navigation or transformation remains available rather than starting a marquee

### Requirement: Accurate native gesture release
The Editor SHALL route signed, client-relative pointer samples to captured marquee and transform gestures and leave other input behavior unchanged.

#### Scenario: Release at a different position from the last move
- **WHEN** a user moves the pointer again between the last preview and button up
- **THEN** use the button up coordinates to commit the gesture, not the preview or a later cursor position

#### Scenario: Interrupted transform
- **WHEN** focus, window dimensions or capture change before release or Escape cancels the transform
- **THEN** roll back the entire preview without creating history and stop consuming drag samples

### Requirement: Overlapping objects
The Editor SHALL allow choosing between overlapping pickable objects under the cursor without disabling the foreground object's visibility.

#### Scenario: Pierce and search
- **WHEN** Ctrl and right click open the menu
- **THEN** show a searchable depth-ordered list limited to actual hits, excluding hidden or unpickable objects; Ctrl+Shift and right click adds rather than replaces

#### Scenario: Cycle hits
- **WHEN** the user repeats ordinary clicks at the same Scene location with no competing handle
- **THEN** cycle through eligible hits and restart at the front after another action
