# wang-kdf

English | [简体中文](README-CN.md)

PBKDF2-HMAC-SHA256 key derivation (RFC 8018).

## APIs

- `Pbkdf2Sha256Hex`/`Pbkdf2Sha256Text` with iteration and dkLen controls
- RFC 6070/8018 test vectors verified
- Built on Wang `Crypto.HmacSha256Hex`

## Test

```bash
wang test libraries/wang-kdf/tests/*.test.wang
wang test --native libraries/wang-kdf/tests/*.test.wang
```
