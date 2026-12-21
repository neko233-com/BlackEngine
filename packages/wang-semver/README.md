# wang-semver

English | [简体中文](README-CN.md)

Semantic version parsing, formatting and precedence comparison for Wang.
Pure Wang, no host bindings.

- 2026-12-19: expanded API and VM/native tests.


Constraint matching supports OR (`||`), hyphen ranges (`1.2.3 - 2.3.4`), partial wildcards (`1.2.x`, `1.*`), caret/tilde, comparators, AND clauses, and SemVer prerelease tuple rules.
