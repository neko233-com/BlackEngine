# wang-archive

[English](README.md) | 简体中文

支持 **stored（method 0）**、**DEFLATE（method 8）**、ZIP64 结构与传统 ZipCrypto 解密的 ZIP 读写库，并提供 CRC32。

## API

- `NewZip` / `AddStored` / `AddDeflated` / `Build`：生成 ZIP local header、central directory 和 EOCD；`AddDeflated` 使用确定性 fixed-Huffman DEFLATE。条目数、偏移、压缩前/后大小超过经典 ZIP 限制时自动生成 ZIP64；`EnableZip64` 可对小归档强制启用 ZIP64 元数据，便于工具链验证。
- `Parse`：读取 EOCD、ZIP64 locator/record 与 central directory ZIP64 extra，通过 local header 定位数据，校验长度与 CRC32，并使用 [`wang-deflate`](https://github.com/neko233-com/wang-deflate) 解压 method 8。
- `ParseWithPassword(hex, password)`：解密传统 ZipCrypto 条目，并校验 12 字节加密头与最终 CRC；AES 加密条目显式返回不支持。
- `Find`：按名称返回条目解压后的 hex 数据。
- `Crc32`：按 hex 字节计算 ZIP CRC32。
- `src/Resources.wang`：校验内置清单和 ZIP 测试夹具。

## 边界

DEFLATE 写入采用确定性 greedy LZ77 + fixed-Huffman，不是动态 Huffman/最优压缩率实现。当前仅提供传统 ZipCrypto **解密**用于旧包恢复；该算法本身较弱，因此不提供加密写出。AES/ZIP 加密、分卷、构建后归档修改和 data descriptor 流式输出尚未实现。长度为 0 的目录条目允许存在。

默认资源位于 `src/resources/`；仅测试使用的 ZIP 夹具位于 `tests/resources/`。

## 测试

```bash
wang test tests/Archive.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Archive.test.wang
wang test --native tests/Resources.test.wang
```

## 许可证

MIT。
