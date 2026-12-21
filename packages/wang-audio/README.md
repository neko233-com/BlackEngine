# wang-audio

English | [简体中文](README-CN.md)

WAV header parsing and audio magic detection.

## APIs

- `Detect` WAV/MP3/OGG/FLAC/MIDI
- `ParseWav` fmt/data chunks with channels, rate, bits, byteRate and duration
- `DurationMs` shortcut

## Test

```bash
wang test libraries/wang-audio/tests/*.test.wang
wang test --native libraries/wang-audio/tests/*.test.wang
```
