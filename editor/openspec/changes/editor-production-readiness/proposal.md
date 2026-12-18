## Why
Large projects make full scans and repeated hashing expensive. Unsaved drafts, external modifications and secondary contexts must survive normal editor operations without silent data loss.

## What Changes
Bound document reads and history, add local draft recovery, protect dirty close requests and restore the workspace WGL context. Cache hierarchy mappings and asset search data. Publish a reproducible inventory of remaining work.

## Impact
Windows editor, focused tests and documentation. No installed product, project migration, distribution build or new scripting backend.
