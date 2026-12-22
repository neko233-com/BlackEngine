## Context

The ordinary Wang Git installer checks out a named tree. Limiting WBC to reachable modules alone cannot prevent tests from entering that tree.

## Goals / Non-Goals

Export source for one self-contained package, including nested relative imports, licenses and selected runtime data. Leave development tags and the Wang installer untouched.

## Decisions

Use Wang's portable graph as the source of identities and import edges. Compare a fresh staged graph and publish only to an absent destination. Reject dependencies that would require another package or the user's cache. Only explicit runtime files enter the tree. Keep receipts outside it.

## Risks / Trade-offs

An export becomes a clean Git dependency only when distributed from its own clean tree and history. A branch in a development repository may still expose development files. No remote, package lock or prior tag is modified.
