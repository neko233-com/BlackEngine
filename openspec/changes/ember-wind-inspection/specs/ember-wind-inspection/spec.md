## ADDED Requirements

### Requirement: EMBER has an independent close-up gesture
The native player SHALL show the fox following a drifting leaf and blowing it away on the six-second inspection clock.

#### Scenario: The leaf approaches the nose
- **WHEN** the player inspects EMBER through the approach, pause and exhalation
- **THEN** the foreground leaf SHALL pause at the muzzle before rising
- **AND** the eyes and whiskers SHALL animate without moving the base illustration
- **AND** the ear SHALL occlude the rear leaf

#### Scenario: The loop ends
- **WHEN** an inspection reaches six seconds with a fixed viewpoint
- **THEN** the rendered card SHALL match its initial pose
- **AND** the frame and title SHALL remain fixed throughout the animation
- **AND** leaving the inspection SHALL restore the previous table without a transaction
