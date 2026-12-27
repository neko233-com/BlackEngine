## Why
The iOS host needs bounded device submission without changing game timing or render quality.
## What Changes
Select lanes at startup and fence Metal resource reuse through GPU completion.
## Capabilities
### New Capabilities
- `adaptive-rhi` defines startup selection and device ownership.
## Impact
Runtime policy, iOS template, authoring inventory and headless tests.
