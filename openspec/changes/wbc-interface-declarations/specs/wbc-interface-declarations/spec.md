## ADDED Requirements

### Requirement: Verified interface declaration slots

The module reader SHALL count interface declarations separately only after validating the mirror and method records, the declaring interface, receiver and call ABI, and matching absence of code.

#### Scenario: Concrete dispatcher

- **WHEN** a valid image has a virtual interface declaration and lowered concrete implementation
- **THEN** declaration count increases by one and unresolved count remains zero

#### Scenario: Concrete code missing

- **WHEN** a concrete class lacks a method body or a module declares an extern
- **THEN** the missing body cannot be credited as an interface declaration and complete WBC remains blocked

#### Scenario: Inconsistent records

- **WHEN** duplicated, misaligned or incompatible records disagree about owner, signature, method identity or code
- **THEN** reject the image without publishing partial counts

#### Scenario: No executable code

- **WHEN** an archive has only interface declarations
- **THEN** zero executable methods cannot pass the complete-WBC gate
