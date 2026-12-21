# wang-crypto

[English](README.md) | 简体中文

基于小写十六进制字节字符串的纯 Wang 密码学原语。不使用宿主密码库或位运算；VM、native 与 AOT 运行同一份代码。

- AES-128/192/256 ECB 块加解密（`AesEncryptBlockHex` / `AesDecryptBlockHex`），覆盖 FIPS 197 向量。
- AES-CBC 原始与 PKCS#7 填充（`AesCbcEncryptRawHex` / `AesCbcDecryptRawHex`、`AesCbcEncryptHex` / `AesCbcDecryptHex`），带填充校验。
- AES-CTR：128 位大端计数器递增（`AesCtrHex`）与小端计数器（`AesCtrLeHex`，兼容 WinZip AES）。
- HMAC-SHA1（`HmacSha1Hex`）、PBKDF2-HMAC-SHA1（`Pbkdf2Sha1Hex`），覆盖 RFC 2202 / RFC 6070 向量。
- HKDF-SHA256 Extract/Expand 一次性接口（`HkdfExtractSha256Hex`、`HkdfExpandSha256Hex`、`HkdfSha256Hex`），覆盖 RFC 5869 向量。
- 常量时间十六进制比较（`EqualHex`），以及来自 `Uuid.New` 的随机十六进制字节（`RandomHex`）。

限制：无 AES-GCM/CCM/OCB 认证模式、无 ChaCha20-Poly1305、无非对称密码或内存困难型密钥派生；AES 表按调用重建，大批量处理同一密钥时再考虑吞吐优化。HMAC-SHA1/PBKDF2-HMAC-SHA1 仅用于兼容旧协议（WinZip AES、旧 ZIP 工具），不属于新的密码学推荐方案。
