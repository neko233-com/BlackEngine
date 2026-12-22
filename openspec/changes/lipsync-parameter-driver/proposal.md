## Why

Animated characters need mouth movement driven by decoded audio even when the renderer pauses, redraws or changes frame rate. The existing Live2D data package already identifies the mouth parameters. It has no audio analysis stage.

## What Changes

- Add an optional Wang library that measures PCM16 energy in fixed windows on the audio sample clock, with configurable thresholds, attack and release.
- Build a seekable envelope from a bounded WAV using Wang's existing PCM16 inspector.
- Exercise the public parameter blend with the real Live2D data library in a separate example project.

## Impact

The base package requires no external runtime. Audio acquisition, decoding compressed media, phoneme recognition and rendering remain outside this change. No character or voice assets are shipped.
