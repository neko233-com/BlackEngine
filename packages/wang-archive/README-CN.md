# wang-archive

[English](README.md) | 简体中文

支持 **stored（method 0）** 与 **DEFLATE（method 8）** 条目的 ZIP 读写库，并提供 CRC32。

## API

- `NewZip` / `AddStored` / `AddDeflated` / `Build`：生成 ZIP local header、central directory 和 EOCD；`AddDeflated` 使用确定性 fixed-Huffman DEFLATE。
- `Parse`：读取 central directory，通过 local header 定位数据，校验长度与 CRC32，并使用 [`wang-deflate`](https://github.com/neko233-com/wang-deflate) 解压 method 8。
- `Find`：按名称返回条目解压后的 hex 数据。
- `Crc32`：按 hex 字节计算 ZIP CRC32。
- `src/Resources.wang`：校验内置清单和 ZIP 测试夹具。

## 边界

DEFLATE 写入采用确定性 greedy LZ77 + fixed-Huffman，不是最优压缩率实现；尚未实现 ZIP64、加密 ZIP、分卷和归档修改。长度为 0 的目录条目允许存在。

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
