## ADDED Requirements

### Requirement: Optional regional asset selection
The system SHALL leave assets unchanged unless a regional vendor profile is explicitly selected.

#### Scenario: Ordinary project
- **WHEN** the caller omits a profile
- **THEN** the project uses its original files

#### Scenario: Reviewed asset set
- **WHEN** an enabled profile specifies assets for a regional storefront
- **THEN** all selected variants use the same directory, original basename plus _audit and original final extension

#### Scenario: Missing or ambiguous variant
- **WHEN** any selected path is missing, unsafe or ambiguous
- **THEN** validation fails before applying a partial mapping
