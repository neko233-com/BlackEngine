## Why

A shallow Git clone of a development tag still includes its test and sample trees. An import graph does not constrain the files that Git transfers.

## What Changes

Export a new local, standalone source tree from the checked package entry. Reject test sources, test annotations and unsupported external dependencies. Leave the checkout, compiler, locks and shared cache unchanged.

## Capabilities

### New Capabilities

- `library-consumer-export` produces an explicit source tree for consumers.

## Impact

BlackEngine CLI and an independent Wang planner. No automatic Git operations or release steps.
