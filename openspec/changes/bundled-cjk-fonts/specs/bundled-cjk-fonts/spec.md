## ADDED Requirements

### Requirement: Offline bilingual font source

The engine MUST support offline bilingual font source.

#### Scenario: Clean checkout
- **WHEN** the developer cooks a Chinese and English corpus using either family
- **THEN** the engine MUST load the bundled TTF without a GUI checkout or installed font and emit an atlas with the matching OFL notice

#### Scenario: Bad font
- **WHEN** font or license bytes differ from the pinned digest
- **THEN** cooking MUST fail before publication
