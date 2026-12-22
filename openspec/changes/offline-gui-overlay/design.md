## Context

The current build-bin and symbols commands expose no manifest override. Offline Git resolution still requires a local Git executable. A prepared source bundle is not a Git checkout.

## Decisions

- Verify the consuming lock against the runtime manifest and the exact provisioned GUI tree. Redirect only a private manifest copy. Do not alter the user's manifest, lock, cached files or source.
- Limit copied files to local Wang import candidates, associated manifests and locks. Reject unrecognized dependency forms, redirects, byte inclusions and out-of-bounds inputs. The compiler remains authoritative for the final symbols closure.
- On a cold miss use the original root and GUI identities in the cache index. Compare source and overlay content before accepting staged work. A valid warm hit needs only the normal input and artifact verification.

## Limits

Only the engine editor and reviewed in-tree demos are in scope. No package installation, original lock rewrite, implicit download, Git emulation or compiler modification.
