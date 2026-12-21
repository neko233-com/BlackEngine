# wang-jwt

[English](README.md) | 简体中文

HS256 JWT 签名/校验，自带 base64url 处理（通过内置 `baseenc`）和 claims 辅助函数。

- `VerifyHs256At`：校验 HS256 签名，并按可选的时钟偏差容限强制检查 exp/nbf。
