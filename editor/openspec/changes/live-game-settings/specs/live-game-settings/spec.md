## ADDED Requirements
### Requirement: Live inspector feedback
The editor SHALL distinguish the latest signed local Live publication from editable game settings and static screenshots.
#### Scenario: Edit while playing
- **WHEN** the author saves a new speed and then a palette in a gameplay Live session
- **THEN** report both commits with the effective group without replacing the child process, and keep undo available
#### Scenario: Pending or incomplete status
- **WHEN** a draft changes or a commit line has not fully arrived
- **THEN** no new version is displayed as published
