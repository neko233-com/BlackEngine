## ADDED Requirements

### Requirement: Trusted release inputs
The release stage SHALL bind one native Wang executable and the checked editor GUI pin to a local host-specific runtime manifest.

#### Scenario: Wrong dependency
- **WHEN** the checked GUI commit, tag or origin disagrees with the editor lock
- **THEN** the release stage refuses to publish a runtime

### Requirement: Deterministic compiler selection
The source resolver SHALL honor explicit compiler inputs before `WANG_EXE` and otherwise select only the sibling release executable. Installed resolution SHALL verify the compiler against the trusted runtime manifest before returning the private path.

#### Scenario: Missing developer compiler
- **WHEN** an explicit developer compiler path is invalid or the default sibling release executable is absent without an override
- **THEN** resolution fails without switching to a different build from PATH or a previous compiler cache

#### Scenario: Installed developer override
- **WHEN** an installed resolver is called with an explicit `-WangExe` and an external `WANG_EXE` configured
- **THEN** the installed resolver uses only a manifest-verified toolchain or reports an error

### Requirement: Compiler-independent bootstrap
The installed host SHALL prepare a verified per-user compiler and GUI tree without depending on an existing Wang installation or Git.

#### Scenario: Offline startup
- **WHEN** the installer supplies the pinned bytes and network use is disabled
- **THEN** setup succeeds without network access and a second call reuses the verified files

#### Scenario: Mirror substitution
- **WHEN** the selected mirror supplies bytes other than those recorded by the trusted local manifest
- **THEN** the host refuses publication and a later call may retry with the correct bytes

#### Scenario: Cache damage
- **WHEN** the installed compiler or unpacked GUI files no longer match the release
- **THEN** verification fails and preparation may switch to a new verified generation without overwriting the old one

### Requirement: Installed desktop entry points
The desktop bootstrap SHALL allow only declared, local native applications for the current target whose bytes match trusted release metadata.

#### Scenario: Prebuilt operation
- **WHEN** an installed desktop runtime probe is selected on a host without compiler tools in its search path
- **THEN** the validated binary can report its own status without compiling code or opening a project

#### Scenario: Application substitution
- **WHEN** the declared native executable is missing, linked or changed
- **THEN** retrieval fails before dispatch

### Requirement: Ordered runtime acquisition
The bootstrap host SHALL accept 1–4 jobs, defaulting to two, keep each transfer within the trusted file length and digest, and finish all in-flight work before deciding whether to publish the generation.

#### Scenario: Local mirror fills both missing files
- **WHEN** the cache is empty and an explicit local mirror contains the two matching runtime assets
- **THEN** offline preparation can read both files concurrently and report GUI followed by Wang
- **AND** a later cache hit verifies the generation without transferring either file

#### Scenario: One or more transfers fail
- **WHEN** the compiler or GUI cannot be obtained or does not match the manifest
- **THEN** preparation reports failures in manifest queue order, removes incomplete staging files and leaves the prior generation pointer unchanged
- **AND** retry can use valid files without deleting older generations

#### Scenario: Publication fails after moving the validated directory
- **WHEN** the process has moved its private stage to a new generation but replacing the selection pointer fails
- **THEN** the installer cleans only its own unpublished generation while holding the manifest lease
- **AND** previously prepared generations remain available for verification

#### Scenario: Competing preparation of the same digest
- **WHEN** a second writer attempts preparation while the first holds the digest lease
- **THEN** the second writer cannot change the pointer or remove a prepared directory
