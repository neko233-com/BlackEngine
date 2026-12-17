## Purpose
Inspect artwork and configure official projects without leaving the native workspace.

## ADDED Requirements

### Requirement: Read-only image selection
The editor SHALL show bounded real image thumbnails in Project and show a read-only texture Inspector on single selection without opening the sprite editor, navigating folders, writing files or running project code.

#### Scenario: Browse images
- **WHEN** visible entries include supported PNG, JPEG, BMP, GIF, ICO, restricted SVG, be.texture/1 palette or cooked BTX content
- **THEN** list and grid use the actual pixels with aspect ratio preserved, and bounded cache and file checks apply

#### Scenario: Inspect an engine texture
- **WHEN** the user selects a .texture.json file or .betex
- **THEN** preview the palette or first cooked layer without invoking the importer; activating a palette still opens its read-only JSON source

#### Scenario: Inspect transparency
- **WHEN** an image is selected and a channel is chosen
- **THEN** show its dimensions and the composite over a checkerboard or the selected R, G, B or alpha channel; allow a larger view

#### Scenario: Reject and recover
- **WHEN** a file is linked, too large, damaged or contains unsupported active SVG content
- **THEN** do not follow external references or show stale pixels as the new file; navigation remains available

#### Scenario: Explicit import
- **WHEN** the user activates a valid PNG under assets
- **THEN** retain the existing guarded sprite import flow; non-PNG previews never acquire import write access

### Requirement: Project and build settings
The editor SHALL expose bilingual, keyboard-accessible Project Settings and Build Settings windows using actual project data and existing operations.

#### Scenario: Configure a player
- **WHEN** the user changes game fields in Project Settings
- **THEN** the game document uses normal validation, undo, explicit save and stale-writer protection, and application identity stays read-only

#### Scenario: Review a build
- **WHEN** the user opens Build Settings
- **THEN** show the project and applicable build state without launching tools, route explicitly requested tasks through the trusted runner, and block input to background panes
