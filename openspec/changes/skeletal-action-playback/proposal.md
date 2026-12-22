## Why

The combat clock and shader already agree on strike events. The original warrior's elbow and grip still use fixed offsets. Imported locomotion runs in a separate viewer.

## What Changes

- Add procedural joint tracks to the existing rig sampler, with an interruptible blend and a world-step notification latch.
- Drive the original Warrior's sword arm from accepted actions in the rigged player. Add a bounded replay with mapped inputs.

## Capabilities

### New Capabilities

- `skeletal-action-playback` connects accepted skill steps to sampled local transforms.

## Impact

Asset library and ChronoArena. No imported art, lock, saved tape or default balance change.
