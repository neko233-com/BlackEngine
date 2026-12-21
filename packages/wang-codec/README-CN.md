# wang-codec

[English](README.md) | 简体中文

用于线协议、存档和 ID 的纯 Wang 二进制/文本编解码器。

- LEB128 varint：`Uleb128Hex` / `DecodeUleb128Hex`、`Sleb128Hex` / `DecodeSleb128Hex`，带溢出保护与部分读取 `Next`。
- ZigZag：`ZigZagEncode64` / `ZigZagDecode64`。
- Base58（Bitcoin 字母表），保留前导零：`Base58EncodeHex` / `Base58Decode`。
- Base62（`0-9A-Za-z`），保留前导零：`Base62EncodeHex` / `Base62Decode`。
- 解码器返回 `Ok`、`Bytes` 和 `ErrorAt`；非法字符会在第一个错误下标处失败。

限制：完整 10 字节 int64 极值的 SLEB128 因子会溢出有符号 int64 运算（9 字节 LEB 范围内精确）；BaseX 编解码使用 O(n^2) 字节除法，适用于 key/token，不面向 MB 级大块数据。
