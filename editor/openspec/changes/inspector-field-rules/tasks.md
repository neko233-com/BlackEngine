## 1. Inspector
- [x] 1.1 Implement validated snapshot and shared search/rendering policy
- [x] 1.2 Document a copyable bilingual project example
- [x] 1.3 Run interpreter and native rule tests
- [ ] 1.4 Verify Full HD native Inspector behavior

## Evidence
2026-12-13: tests/inspector_rules.test.wang 5 passed on each backend, 0 failed and native 0 unsupported. The windowless tests/inspector_rules_storage.ps1 loaded the exact guide, verified absent defaults, and rejected traversal, a junction, oversized input, malformed UTF-8 and multiple hard links. Desktop UI not run under the background-only constraint.
