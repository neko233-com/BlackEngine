## 1. Inspector

- [x] 1.1 Route Project WAV selection through the validated browser path and snapshot checks
- [x] 1.2 Implement PCM16 peak indexing, waveform rendering, pointer gestures, keyboard ranges and F8 diagnostics
- [x] 1.3 Connect explicit audition, pause, resume, loop, stop and bounded cleanup

## 2. Verification

- [x] 2.1 Exercise invalid metadata, boundary queries, ranges and silent player state in the interpreter and native backend
- [x] 2.2 Exercise both channel layouts at 32 MiB and query 3840 columns without file or device access
- [x] 2.3 Replay 2D and 3D projects at all three client sizes and verify immutable sources
- [ ] 2.4 Verify the private GUI with native fonts, pointer capture, keyboard focus, dock changes and display scaling
- [ ] 2.5 Verify audible playback and forced driver errors on Windows hardware including disconnection, focus loss, looping, pause and close

## 3. Import pipeline follow-up

- [ ] 3.1 Add non-destructive mono conversion, normalization and sample rate overrides with undo and source preservation
- [ ] 3.2 Support platform-specific import settings, codec selection, loading strategy and size reporting
- [ ] 3.3 Compare editor audition with exported audio on Windows, Web and mobile targets using the same import profile
