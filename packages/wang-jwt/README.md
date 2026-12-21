# wang-jwt

English | [简体中文](README-CN.md)

HS256 JWT signing/verification with self-contained base64url handling (via built-in `baseenc`) and claims helpers.

- `VerifyHs256At`: verifies HS256 signature and enforces exp/nbf with optional clock-skew leeway.
