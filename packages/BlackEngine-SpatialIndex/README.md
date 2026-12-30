# SpatialIndex independent source package (development phase)

Own SemVer 0.1.0; official Wang1.0.11, BlackEngine >=0.5.0. One authoritative implementation at `src/SpatialIndex.wang` with no external dependencies; original root tests retain unchanged logic and import this source by exact local path. Independent installation and package-local representative actual qualification pending. No GUI, physical target or whole engine claim.

```bash
wang check . --ownership
wang test . --strict
wang test . --wbc --strict
wang test . --native --strict
```
