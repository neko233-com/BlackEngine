## Why

Installing a public Wang plugin must be possible on machines without Git or with no access to the original remote.

## What Changes

Select a built-in, separately packaged Wang downloader for HTTP(S) Git. Offer a verified mirror and a user-controlled Git path. Pin the source and keep previous versions intact.

## Capabilities

### New Capabilities
- `engine-plugin-download` provides explicitly requested plugin acquisition.

### Modified Capabilities

None.

## Impact

Desktop distribution, tools/be.ps1 and focused integration checks. No account, credential or project hook integration.
