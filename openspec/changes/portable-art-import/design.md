## Context

A Unity package can mix source code, native plugins, metadata, media and models. A portable export from Unreal Editor can be a single GLB.

## Goals / Non-Goals

Support local review and content-addressed import. Leave code, native UE serialization, shader translation, conversion of FBX rigs, material binding and redistribution rights outside this importer.

## Decisions

Only the trusted importer is compiled. A fresh lease contains a copy of a regular input file. Gzip and tar checks bound compressed input to 128 MiB, output to 256 MiB and GUIDs to 65536. Use GUID-based filenames, never archive paths. Inspect before copying selected spans. Separate source files from the library group and keep their mapping in report.json. Validate a staged catalog before publishing a new directory. Use the existing library importer to publish a complete group after digest verification.

## Risks / Trade-offs

Bounded in-memory extraction trades memory for deterministic parsing. A malformed recognized file rejects the batch. Unsupported formats can require export from the original application. Archive structure and container checks cannot prove visual parity. Same-name imports replace the current group index, so keep independent groups under distinct names.
