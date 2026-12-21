## ADDED Requirements

### Requirement: Optional native hand window
The standalone HandWindow example SHALL run independently of the template dependency list and map native pointer samples to the same card rules.

#### Scenario: Playing a card
- **WHEN** a pointer presses an affordable card, moves over an empty lane and releases
- **THEN** the same lane and energy result as in the headless replay is displayed

#### Scenario: Bounded verification
- **WHEN** the example runs its explicit smoke mode
- **THEN** the native window captures its GPU backbuffer, checks input transitions and exits
