## Why
GUI code and its fonts must have a single independent upstream shared by different Wang applications.

## What Changes
- Declare the public `wang-gui` Git release tag `v0.1.0` in `editor/wang.toml` and pin its commit in `editor/wang.lock`.
- Prepare the package cache explicitly and verify it locally for editor builds, font loading, source checks and offline reproduction.

## Impact
The change covers editor builds, tests, package source staging and editor fonts. Game font cooking continues to read `assets/fonts` in BlackEngine. The editor consumes GUI code from the package cache without a vendored copy.
