## Why

Exercise signed hot updates and multiplayer sessions on one development machine without shipping a service in games.

## What Changes

Opt-in developer services and explicit HTTP updates

## Capabilities

### New Capabilities
- `local-test-services`: Opt-in developer services and explicit HTTP updates

## Impact

Bind only 127.0.0.1; restrict GET to public manifest and content names. HTTP is explicit, warns once per update invocation and never replaces HTTPS on failures. Retain signature and hash verification, no redirects. Separate local socket tool pairs players by room and tick.
