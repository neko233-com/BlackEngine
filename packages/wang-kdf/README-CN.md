# wang-kdf

[English](README.md) | 简体中文

PBKDF2-HMAC-SHA256 密钥派生（RFC 8018）。

## API

- `Pbkdf2Sha256Hex`/`Pbkdf2Sha256Text` 可控迭代次数与 dkLen
- 通过 RFC 测试向量校验
- 基于 Wang `Crypto.HmacSha256Hex`

## 测试

```bash
wang test libraries/wang-kdf/tests/*.test.wang
wang test --native libraries/wang-kdf/tests/*.test.wang
```
