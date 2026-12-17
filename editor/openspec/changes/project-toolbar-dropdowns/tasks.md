## 1. Authoring
- [x] 1.1 Implement declarative parent and child rows, validation and searchable indexing
- [x] 1.2 Connect anchored native dropdowns, keyboard navigation and stale-choice rejection
- [x] 1.3 Document a project-owned example and execution limits
- [x] 1.4 Include an inactive starter in the Editor source payload and verify the MSI layout and hashes
- [x] 1.5 Implement hover selection without stealing keyboard focus
## 2. Verification
- [x] 2.1 Check both Wang backends and OpenSpec
- [x] 2.2 Exercise the native window, hot refresh, explicit trust and legacy buttons

Windows x64 / RTX 5070 Ti, 2026-12-13. Evidence in build/:
- toolbar-suite-7b11c34dbdcf4d1b9bde79897765181f: 175 interpreter and 175 native checks on the same inputs.
- toolbar-groups-7fe714507de144d483956d9871d43f47: HWND messages and nine GPU frames; toolbar-6ffd7c836df64fb89b4ed9fda4572cdf: legacy; review-ed8267b1589f41f3b92171141a771f4f: registration through the workspace and one explicit execution of the example.
- msi-954bdc63d7c9441894aba0c438255e02: source rebuild and 57 cabinet files. toolbar-package-a05fdacbe0b647a0a16cf714b7480550/proof.json: extracted binary with default, copied and registered project states. No replacement of the active local installation.
