# wang-crypto

English | [简体中文](README-CN.md)

Pure Wang cryptography primitives on lowercase hex byte strings. No host crypto or bitwise operators; VM, native and AOT run the same code.

- AES-128/192/256 ECB block encrypt/decrypt (`AesEncryptBlockHex` / `AesDecryptBlockHex`), FIPS 197 vectors covered.
- AES-CBC raw and PKCS#7 padded (`AesCbcEncryptRawHex` / `AesCbcDecryptRawHex`, `AesCbcEncryptHex` / `AesCbcDecryptHex`), with padding validation.
- AES-CTR with 128-bit big-endian counter increment (`AesCtrHex`) and little-endian counter (`AesCtrLeHex`, WinZip AES compatible).
- HMAC-SHA1 (`HmacSha1Hex`), PBKDF2-HMAC-SHA1 (`Pbkdf2Sha1Hex`), RFC 2202 / RFC 6070 vectors covered.
- HKDF-SHA256 Extract/Expand one-shot (`HkdfExtractSha256Hex`, `HkdfExpandSha256Hex`, `HkdfSha256Hex`), RFC 5869 vectors covered.
- Constant-time hex compare (`EqualHex`) and random hex bytes from `Uuid.New` (`RandomHex`).

Limits: no AES-GCM/CCM/OCB authenticated modes, no ChaCha20-Poly1305, no asymmetric crypto or key derivation memory-hard modes; AES tables are rebuilt per call, favor throughput only after batching keys. HMAC-SHA1/PBKDF2-HMAC-SHA1 are provided for legacy protocol compatibility (WinZip AES, older ZIP tooling), not as new cryptographic recommendations.
