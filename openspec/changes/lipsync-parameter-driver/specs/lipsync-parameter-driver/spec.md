## ADDED Requirements

### Requirement: Analyze complete PCM frames on the audio clock

The library SHALL accept interleaved mono and stereo little-endian PCM16 in caller-supplied blocks. It SHALL derive window boundaries from sample rate and elapsed audio time, and normalize energy over every sample in a window.

#### Scenario: Opposite-phase stereo with uneven blocks

- **WHEN** identical frames with opposite channel signs arrive in different valid block sizes
- **THEN** the same completed windows have the same nonzero RMS and mouth opening without fractional timing drift

#### Scenario: Invalid block

- **WHEN** a block is out of range or ends inside an audio frame
- **THEN** the driver reports a diagnostic without consuming the block or losing a previously accepted prefix

### Requirement: Close the mouth predictably

The driver SHALL apply a configurable noise threshold and time-based attack and release, and SHALL distinguish end-of-stream, reset and disconnect.

#### Scenario: Short final window

- **WHEN** the caller finishes a stream with fewer samples than a full window
- **THEN** the driver publishes that window once using its actual duration and approaches zero as silent audio frames elapse

#### Scenario: Device disconnects

- **WHEN** a device disconnects during an unfinished window
- **THEN** the output closes immediately, further input is rejected until a valid open, and the next stream has no residual energy

### Requirement: Import a bounded WAVE and blend authored parameters

The package SHALL use the standard PCM16 WAVE inspector and expose a seekable track. A separate example SHALL combine the normalized value with authored motion on the parameter IDs declared in the Live2D LipSync group.

#### Scenario: Unsupported or malformed source

- **WHEN** the WAV is truncated, compressed, empty or exceeds the analysis budget
- **THEN** the result contains an error and no playable partial track

#### Scenario: Repeated render at a fixed cursor

- **WHEN** an application samples the same audio cursor twice with the same original motion pose
- **THEN** the mouth parameters match on both samples, and unrelated parameters keep their values
