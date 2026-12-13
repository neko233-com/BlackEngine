## ADDED Requirements

### Requirement: Native input to GPU matrix
The Windows probe SHALL validate each distinct input sequence against independent gameplay expectations and nonempty GPU output.

#### Scenario: Complete run
- **WHEN** all 131072 cases run
- **THEN** each key occurs once and returns its final state, clock phase and GPU fingerprint

#### Scenario: Invalid evidence
- **WHEN** records are truncated, out of order, inconsistent with input or blank
- **THEN** the check fails without a passing report
