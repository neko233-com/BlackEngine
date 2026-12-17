## ADDED Requirements

### Requirement: Build portable font assets
The offline compiler MUST build a bounded BEF1 grayscale atlas, per-glyph metrics, source metadata and license from a supplied corpus and known static font.

#### Scenario: Bilingual text
- **WHEN** Chinese and English input contains repeated characters
- **THEN** output each supported scalar once in deterministic order plus the fallback and space, with a valid advance and glyph bounds

#### Scenario: Bad input or conflicting output
- **WHEN** a source is malformed, unsupported, exceeds limits or an output destination already exists
- **THEN** fail without publishing a partial result or replacing a user file
