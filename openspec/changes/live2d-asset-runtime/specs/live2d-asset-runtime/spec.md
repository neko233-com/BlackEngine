## ADDED Requirements

### Requirement: Read model references without opening files

The package SHALL parse a supported model declaration, report its model file, textures, named expressions, grouped motions and auxiliary paths, and check them against a caller-supplied relative file inventory.

#### Scenario: Valid declarations

- **WHEN** a version 3 declaration refers to a motion, sound and numbered textures and defines blink and mouth parameters
- **THEN** the exact file paths and parameter IDs are available without loading binaries or executing asset code

#### Scenario: Invalid replacement

- **WHEN** a new declaration contains a traversal path or a required file is absent
- **THEN** validation returns a diagnostic and the last accepted model stays usable

### Requirement: Apply expression operations to sampled values

The package SHALL support Add, Multiply and Overwrite, with Add as the default, using a finite input weight from zero to one.

#### Scenario: Weighted expression

- **WHEN** an expression is applied at half weight
- **THEN** every affected value is halfway between its base and fully applied value, leaving unrelated parameters unchanged

### Requirement: Sample validated version 3 motion curves

The package SHALL support linear, monotone cubic Bezier, stepped and inverse-stepped curves at explicit nonnegative seconds. It SHALL reject malformed segments, inconsistent counts and unsupported targets before application.

#### Scenario: Loop and end boundaries

- **WHEN** sampling the exact duration
- **THEN** a one-shot returns its final values and a loop samples the first frame

#### Scenario: Bad candidate

- **WHEN** a truncated or backward curve is submitted
- **THEN** the candidate fails and the previously accepted track remains available

### Requirement: Read-only project inspection
The asset CLI SHALL accept an explicit project model under assets, validate its declared files using exact relative names and report sampled motions and expressions. It MUST reject missing, linked, mismatched or invalid inputs without creating sidecars. The model binary MUST remain opaque.

#### Scenario: Sample a declared animation
- **WHEN** the declared motion is sampled at 500 ms
- **THEN** the JSON report gives its grouped parameter values, expression operations, sound reference and texture dimensions with no claim of a loaded drawable

#### Scenario: Unsafe or stale model
- **WHEN** any referenced component is linked, missing or mismatched, or the model changes after inventory approval
- **THEN** inspection fails before publishing a successful report and no project metadata is written
