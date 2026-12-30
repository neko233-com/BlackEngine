# Timeline sole-source package (development)

Independent version0.1.0, exact official Wang1.0.11; BlackEngine >=0.5.0. Sole original pure implementation at `src/Timeline.wang`, no external dependencies. Existing root tests and renderer users reference this implementation only; no new duplicate nominal types. Package-local and original linked tests pending current qualification. No physical animation/renderer/GUI/Full claim.

```bash
wang check . --ownership
wang test . --strict
wang test . --wbc --strict
wang test . --native --strict
```
