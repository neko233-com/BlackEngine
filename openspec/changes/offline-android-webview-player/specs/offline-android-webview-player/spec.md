## ADDED Requirements

### Requirement: Offline Android project player
When building an Android GPU gameplay project, BlackEngine MUST package the exact Web player files in an APK-local WebView asset directory, MUST block remote-origin requests, and MUST omit the Android `INTERNET` permission.

#### Scenario: Project APK
- **GIVEN** a valid GPU project and Wang Wasm ABI v2
- **WHEN** `tools/player.ps1 android -Project <dir>` builds the project
- **THEN** the APK contains the Web player entry, host modules, gameplay WASM, scene and project resources under `assets/site/`
- **AND** the APK can load its player from the packaged local asset origin without network access

#### Scenario: Unsupported distribution mode
- **GIVEN** Android project gameplay is built with the current WebView player
- **WHEN** a caller requests AAB output or a custom release keystore
- **THEN** the build fails with an explicit unsupported-mode error instead of returning a debug APK under a different requested mode

### Requirement: Persistent Wang project session
The Web gameplay host MUST verify Wang Wasm ABI v2, load a project bundle once per Wasm instance, preserve Wang VM state across repeated frame calls, and unload the session when the game is destroyed.

#### Scenario: Consecutive gameplay frames
- **GIVEN** a project with mutable Wang gameplay state and a loaded bundle
- **WHEN** the host sends repeated ticks and held input to the same Wasm instance
- **THEN** state advances continuously across frames without recompiling or replaying the entire input history

#### Scenario: ABI mismatch
- **GIVEN** a Wang Wasm runtime without the persistent ABI v2 exports
- **WHEN** the Web host initializes the gameplay module
- **THEN** initialization fails with a clear ABI error

### Requirement: BlueStacks Air Android acceptance
On macOS, `-VerifyInstall` for the Android project player MUST resolve BlueStacks Air, verify a rendered frame, and save a nonblank screenshot and machine-readable report. When the project enables `hud: "player-position"`, the verifier MUST also verify pause/resume; without that HUD, pause/resume MUST be reported as not tested and Android Back MUST retain normal activity-close behavior.

#### Scenario: WebView player lifecycle
- **GIVEN** a built offline Android project APK with `hud: "player-position"` and a booted BlueStacks Air instance
- **WHEN** verification installs and launches the APK
- **THEN** the report records the BlueStacks instance, package, APK hash, rendered frame, Android Back pause, touch resume, and screenshot path

#### Scenario: Project without a pause HUD
- **GIVEN** a built offline Android project APK without a pause HUD and a booted BlueStacks Air instance
- **WHEN** verification installs and launches the APK
- **THEN** the report records the rendered frame and marks pause/resume as not tested
- **AND** Android Back keeps its normal activity-close behavior
