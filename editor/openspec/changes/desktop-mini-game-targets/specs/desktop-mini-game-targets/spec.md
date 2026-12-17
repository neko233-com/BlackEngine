## ADDED Requirements

### Requirement: Desktop baseline
The main window SHALL start maximized and constrain restored size to 1920 × 1080 client pixels where the OS work area permits, without shrinking the UI.

#### Scenario: Work area on a Full HD monitor
- **WHEN** window decorations or taskbar reduce available client height
- **THEN** preserve the maximized work area without overflow or scaling

### Requirement: Mini-game export
Build Settings SHALL show WebGPU as the only mini-game graphics backend and reject an engine without the WebGPU renderer.

#### Scenario: Outdated engine
- **WHEN** a mini-game build targets an engine missing the WebGPU renderer
- **THEN** request an engine update without starting an export

### Requirement: Independent targets
Build Settings SHALL expose WeChat and Douyin separately from Windows and launch the engine exporter only on explicit build for a supported, clean gameplay project.

#### Scenario: Export a 2D game
- **WHEN** a clean 2D gameplay project selects Douyin and requests export
- **THEN** dispatch the douyin exporter, not Windows or WeChat, and report its status in Console

#### Scenario: Unsupported or dirty game
- **WHEN** a 3D project or an unsaved project requests mini-game export
- **THEN** no export process starts
