## ADDED Requirements
### Requirement: Opt-in animation package
A standalone game SHALL be able to import the engine Spine 4.3 subset via a Wang path package without depending on the engine application.
#### Scenario: Opt-in animation package check
- **WHEN** a consumer loads local original animation data
- **THEN** both interpreter and native tests resolve the same implementation and yield moving region transforms
