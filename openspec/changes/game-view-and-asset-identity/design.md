## Context
The normal editor is maximized while the existing solo probe uses a small restored window. Separate the time to build, create a player window and attach it from actual frame delivery.

## Decisions
- Preserve profile isolation and owned HWNDs. Test the parent viewport and player pixels independently, including resize. Never substitute a static preview for Play.
- Bind hierarchy labels to existing shape metadata and keep hit targets. Route Project icons by normalized filename, retaining thumbnails first.
- Ownership: main handles Play, QA, OpenSpec and workspace outside hierarchy; hierarchy owns its row renderer and indexing; assets owns browser and icon rules.

## Risks
Windows composition and startup timing differ across machines. Validate on disposable projects, close only owned children and record limitations.
