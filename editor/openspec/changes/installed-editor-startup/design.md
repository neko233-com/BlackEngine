## Context

The process working directory depends on the launcher. A user may have an unrelated project with the default name.

## Goals / Non-Goals

Open the existing workspace from the packaged binary. Keep builds, embedded players and platform integrations separate from loading a project.

## Decisions

Derive the engine root from the actual executable, verify its layout and manifest, and use a private project below the user profile. Validate the seed before preparing a sibling staging directory. Copy the reviewed regular files with exclusive creation and publish the whole directory without replacement. Only reopen a destination marked as an initialized sample. Never regenerate the user's working files.

## Windows Full compatibility entry

Keep canonical `Engine` resolution independent of aliases. For the exact root copy, validate a bounded two-level distribution inventory, the linked runtime metadata, both executable files, and both copies of each private TTF. Full inventories exceed the scene reader's 96-key limit, so this entry uses the bounded JSON token scanner. Use only fixed deployment names. Open regular, single-link files, reject reparse points and verify final handle identity. Hash bytes on that handle through the Windows system CNG provider with one reusable 64 KiB read buffer. Any mismatch stops initialization. Hashes detect accidental installation damage. Publisher authentication precedes execution and remains separate.

## Risks / Trade-offs

An invalid existing project requires user recovery. Filesystem and target checks precede startup. Platform delivery, application signatures and foreground window review are separate acceptance steps.
