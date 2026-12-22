## Context

The same mouth opening should be reproducible from a stream or a small file. Stereo audio can have opposite phase and callback sizes need not divide the analysis window.

## Goals / Non-Goals

Provide a single normalized amplitude control for caller-owned voices. Playback, hardware capture, speech classification and Cubism binary decoding are separate concerns.

## Decisions

- Consume complete signed little-endian PCM16 frames. Refuse partial frames before advancing. Keep only the running sum of squared samples and the fractional frame remainder between calls.
- Publish after each complete window, and once for a nonempty short window at finish. Slew the gated opening by the actual sample duration. Release after the end uses elapsed silent frames. Disconnect closes immediately and invalidates the stream.
- Offline analysis shares the same driver. Store opening values with exclusive frame ends. Seek by the number of audio frames consumed, using no future data.
- Parameter blending uses the original authored value every time. Keep the model-specific adapter in a sibling example package so the base SDK stays reusable.

## Risks / Trade-offs

Windowing introduces a causal delay. Background music, noise and DC offset can open the mouth. Supply isolated voice audio and calibrate the thresholds per voice. Long clips are subject to explicit frame and window budgets.
