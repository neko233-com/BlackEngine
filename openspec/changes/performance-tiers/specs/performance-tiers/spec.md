## ADDED Requirements

### Requirement: Four native quality tiers

The engine SHALL expose Low, Medium, High and Ultra as stable ids with valid, monotonic presets.

#### Scenario: Preset progression

- **WHEN** presets 0..3 are queried
- **THEN** names/labels map bidirectionally, each preset validates, shadow/VSM/GI/particle/post fields increase across tiers, and VSM is disabled on Low/Medium and enabled on High/Ultra

### Requirement: Deterministic device scoring and recommendation

The scorer SHALL clamp inputs and return a deterministic 0..1000 score plus a recommended tier.

#### Scenario: Low, mid and high devices

- **WHEN** low, mid and high device inputs are scored
- **THEN** scores are 0..1000, the mid 8-core/16GB/600 GPU device scores 490 and recommends High, negative inputs score 0, oversized inputs saturate at 1000, and a 4K display lowers a sub-700 score by one tier

### Requirement: Bounded extensible overrides

Overrides SHALL reject unknown keys and invalid values and SHALL preserve the base preset on failed combinations.

#### Scenario: Adjusting High tier

- **WHEN** valid overrides disable VSM and lower render scale are applied to High
- **THEN** only those fields change, base remains untouched, and a zero VSM page count with VSM still enabled is rejected without mutating the base
