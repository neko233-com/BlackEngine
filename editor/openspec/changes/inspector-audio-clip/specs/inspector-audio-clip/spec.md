## ADDED Requirements

### Requirement: Read-only clip selection
The Project panel SHALL route a validated WAV asset to the Inspector without starting playback, recording, or opening an external process.

#### Scenario: A user selects a stereo clip
- **WHEN** a user filters with t:wav and activates a stereo PCM16 asset in a 2D or 3D project
- **THEN** the Inspector shows a separate envelope for each channel and reports the input rate and duration

#### Scenario: A clip is replaced by invalid input
- **WHEN** a selected WAV fails validation
- **THEN** the previous audio and selection are cleared, playback is unavailable and a retry action remains

### Requirement: Bounded waveform analysis
The Inspector SHALL retain only the active bounded source snapshot and a bounded peak index, and amortize index construction across editor ticks.

#### Scenario: Maximum supported file
- **WHEN** a 32 MiB mono or stereo clip is indexed
- **THEN** the index uses at most 4 MiB, each normal update processes at most 65536 frames, and 3840 columns preserve signed extrema

#### Scenario: Zooming across a block boundary
- **WHEN** a visible column partially intersects a cached leaf
- **THEN** samples outside the column cannot affect its minimum or maximum

### Requirement: Sample accurate editing gestures
The Inspector SHALL share a half-open frame range between pointer gestures, keyboard input, playback and diagnostics.

#### Scenario: Capture is cancelled
- **WHEN** a user cancels a drag or the window loses capture
- **THEN** the previous selection and loop state are restored and pointer capture ends

#### Scenario: Inspect one frame
- **WHEN** a user extends a selection by one frame and zooms to the selection
- **THEN** the Inspector displays just that frame and leaves scene and source data unchanged

### Requirement: Explicit audition and cleanup
The Windows adapter SHALL isolate playback memory from the Inspector snapshot and retain any device buffer until the driver releases it.

#### Scenario: Closing a playing clip
- **WHEN** the user switches assets, closes the Inspector preview or leaves the editor
- **THEN** the adapter stops playback and releases returned buffers without an unbounded wait

#### Scenario: Audio driver does not release a buffer
- **WHEN** the device reports an unsuccessful release
- **THEN** the adapter reports a pending release, retries with bounded backoff and refuses a concurrent play request
