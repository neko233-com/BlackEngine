## ADDED Requirements
### Requirement: Visible hit response
Real damage SHALL trigger a six-tick white silhouette without changing enemy behavior.
#### Scenario: Damaged monster
- **WHEN** a monster survives or is hit again
- **THEN** its own alpha mask flashes white and recovers, restarting on each hit
#### Scenario: Lethal hit
- **WHEN** an enemy dies
- **THEN** it leaves the simulation immediately but a bounded visual copy fades away
#### Scenario: Paused
- **WHEN** no game tick elapses
- **THEN** repeated drawing does not advance flash time
