## Context

Projects need reliable Simplified Chinese and English fonts on an offline build machine.

## Decisions

Ship the two pinned Google Fonts static TTF files and their byte-preserved licenses under assets/fonts. Cook only the corpus into BEF1 and leave the player API unchanged.

## Verification

Verify both source hashes and both license hashes. Run font-cook rejection and determinism checks. Compare VM and native samples and inspect bilingual framebuffer output.
