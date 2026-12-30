# Scoped Web Embed SDK cache (Wang 1.0.11)

Current BlackEngine target requirement: >=0.5.0. Selected engine release target
0.5.0 and exact published Wang source 4491d07a67493b749f6df4d2ac8d5968e13a9c49.
This leaf does not qualify the full editor or mobile/native player runtime.

Use an explicit absolute private cache root and verified Wang 1.0.11 compiler:

    pwsh -File tools/web-sdk.ps1 -Action Status -Root /absolute/private/cache -WangExe /absolute/wang
    pwsh -File tools/web-sdk.ps1 -Action Install -Root /absolute/private/cache -Archive /absolute/wang-web-embed-sdk-1.0.11-wasm32-unknown-unknown.zip -WangExe /absolute/wang
    pwsh -File tools/web-sdk.ps1 -Action Require -Root /absolute/private/cache -WangExe /absolute/wang

Status never creates a cache. Install accepts only an explicit local verified
archive or the existing verified cache; there is no network or historical
fallback. The exact archive, receipt, checksums, five flat entries, manifest
and every payload byte must match the current scoped official release. The
content-addressed cache is prepared in an owned sibling directory and
published by atomic directory move. Damaged existing cache fails closed and
is not silently replaced. An explicit archive is checked even on cache hits.
The returned runtimeSha256 refers to the *distinct* gameplay Wasm from the
selected compiler; the installed SDK contains the Embed Wasm only.

Actual official local package 2,141,593 bytes,
SHA-256 71f76b529febf01092276586c814b6ac6d78ac1125ced519d2f72b43882d57cf,
qualified compiler Mac ARM64 plus required host library. The focused
test-web-sdk.ps1 checked actual install/status/require and eight refusals,
including same-size changed/duplicate archive, missing archive, damaged cache,
and invalid explicit archive on verified cache hit. Duplicate archive is
refused by the exact package SHA before extraction (not a generic ZIP test).
Receipt output SHA-256
6923e015287f2bb9ab87a7a5262b7ad6d9379603bf430c76e2f999ebcba770e4.
No physical browser/device, full editor, mobile or native player qualification
is inferred from this cache verification.
