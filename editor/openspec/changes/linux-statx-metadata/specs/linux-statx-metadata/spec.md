## ADDED Requirements

### Requirement: Linux file identity uses a shared metadata layout
The editor SHALL obtain file type, link count, size, modification time and inode from a complete Linux statx record on little-endian x64 and arm64. It SHALL request metadata without following the final symbolic link.

#### Scenario: The browser encounters an alias
- **WHEN** a directory contains a regular file and a symbolic link pointing to that file
- **THEN** the cursor exposes the regular file once and skips the symbolic link

#### Scenario: A replacement has the same timestamp and size
- **WHEN** two single-link files have equal sizes and modification times but distinct inodes
- **THEN** their watcher versions differ

### Requirement: Incomplete metadata fails explicitly
The editor SHALL reject a missing statx symbol, missing required fields and unrepresentable values. Only ENOENT from the Linux query SHALL be treated as a missing path.

#### Scenario: A required field is missing
- **WHEN** a record omits any requested field
- **THEN** the file kind reports unsupported metadata and no usable version is published

#### Scenario: No kernel or libc support
- **WHEN** statx is unavailable or reports ENOSYS or EOPNOTSUPP
- **THEN** a file kind lookup reports the unavailable capability and the directory cursor refuses to start
