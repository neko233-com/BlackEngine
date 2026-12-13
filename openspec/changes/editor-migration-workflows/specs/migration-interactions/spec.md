## ADDED Requirements

### Requirement: Predictable pane transitions
The editor SHALL isolate pane navigation from property mutation.
#### Scenario: Focus a different pane
- **WHEN** the user invokes Inspector with a scene selection
- **THEN** selection and history remain intact and no property is activated
#### Scenario: Edit numeric values
- **WHEN** a user changes a Y rotation in degrees
- **THEN** only the validated commit converts to stored radians and an unchanged draft preserves the original source
#### Scenario: Navigate the preview
- **WHEN** the stopped Game preview is enlarged and panned
- **THEN** the image is clipped to the available area without changing runtime resolution or authored camera values
#### Scenario: Search a collapsed folder
- **WHEN** Project tree search encounters a matching asset in a collapsed directory within scan limits
- **THEN** the asset is discoverable without opening its content
#### Scenario: Navigate Scene
- **WHEN** a camera navigation gesture ends
- **THEN** it does not commit a transform to the document
#### Scenario: Navigate selection history
- **WHEN** a user traverses previous and next object selections
- **THEN** selection changes without consuming document undo or redo
#### Scenario: Identify saved workspaces
- **WHEN** a user renames a saved layout with F2 and later restores preferences
- **THEN** the named slot retains its label and saved layout independently of transient panel maximization
