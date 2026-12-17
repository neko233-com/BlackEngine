## ADDED Requirements
### Requirement: Playable fifty-power pool
The arcade game SHALL expose 50 distinct powers through playable selection and resolve their gameplay using deterministic simulation ticks.
#### Scenario: Choose a new power
- **WHEN** the player changes the offered group and chooses a card
- **THEN** the new power activates, old effects clear and progress for previous powers remains
#### Scenario: Impact
- **WHEN** fireball, rocket or chain lightning activates
- **THEN** burning ground, a moving explosive burst or distinct linked targets respectively result and damage uses existing feedback
