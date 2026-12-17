## Why
Signed Android resource updates need an explicit HTTP option for local feed testing, without allowing a secure endpoint to silently downgrade.

## What Changes
- Enable HTTP only for an explicitly selected origin, with one build warning.
- Exercise real app traffic with a temporary package, host loopback and MuMu.

## Capabilities
### New Capabilities
- `android-feed-transport`: Android origin policy and signed feed verification.

## Impact
Android packaging, networking and developer evidence only. No shared wire changes.
