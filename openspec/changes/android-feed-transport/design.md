## Context
The Android development feed reads fixtures from app-scoped files; that is not network validation.

## Goals / Non-Goals
A signed BEP1 project can choose HTTP at packaging, retaining signature and digest validation. This does not add online code loading, remote manifest-selected hosts, new trust anchors or a new publishing format.

## Decisions
- Generate network security configuration only for explicit plain HTTP, default deny and exact domain. Reject credentials, malformed authorities and query/fragment. Construct requests from the fixed origin and internally generated file names only. No redirects. HTTPS retains normal system certificate checks.
- Verify on a disposable Android 15 MuMu test ID with a host-only HTTP feed over a single reverse tunnel. Never clear user data or modify production samples. Remove only the newly installed package and tunnel.

## Risks / Trade-offs
Plain HTTP exposes traffic and may be blocked, delayed or replayed by the network. Signing protects authenticity, not confidentiality, availability or freshness on a pristine installation. Prefer HTTPS.
