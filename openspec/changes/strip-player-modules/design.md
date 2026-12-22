## Design

Module selection uses the existing Asmdef graph in stable order. The selected source set becomes a staged library entry. Only verified compiler output may supply the list of shipped modules. Compare it to the selected set and the portable compiler graph. Bind the result to project identity, target, archive digest and ABI. Treat missing, unresolved, source-bearing or native-bearing updates as incompatible. Keep signing, anti-rollback and runtime installation separate.

## Ownership

`src/tools/ModuleStrip.wang` owns selection. `src/runtime/WbcModules.wang` owns bounded container inspection. Engine tools own staging, build receipts and compatibility checks. Existing pwsh commands only orchestrate compiler and Wang entry points.
