# Wang toolchain declaration

Each tracked `wang.toml` has an adjacent `wang-toolchain.toml` declaring the exact required Wang language release, currently `1.0.11` / `v1.0.11`. This metadata is a requirement, not evidence that the package compiles or passes tests. The compiler does not automatically enforce this external sidecar in 1.0.11; release and CI gates must validate the exact official release tag, target qualification receipt and target package checksum before using it.

No older compiler compatibility is targeted. Platform assets may be independently qualified before the global Latest release advances; do not substitute an unqualified or missing target. Dependency pins, manifest aliases, source migration and downstream acceptance remain separate, checked changes. Declaring all packages does not certify the entire engine or its GUI, editor, templates, examples, tools, or platform providers.
