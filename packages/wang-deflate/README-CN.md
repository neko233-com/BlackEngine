# wang-deflate

[English](README.md) | 简体中文

纯 Wang 实现的 **raw DEFLATE（RFC 1951）**、**zlib（RFC 1950）** 和 **gzip（RFC 1952）** 解压库。

`wang-deflate` 是 Wang 生态二方库，输入输出均为小写十六进制字节串，并通过 [`wang-crc`](https://github.com/neko233-com/wang-crc) 校验 zlib Adler-32 与 gzip CRC32/ISIZE 尾部。

## 当前能力

v0.3.1 会拒绝截断的存储块、非法十六进制输入、预置 zlib 字典和 gzip 保留标志。支持以下操作。

- stored、固定 Huffman、动态 Huffman DEFLATE block
- LZ77 length/distance 复制，包括重叠回溯复制
- zlib header 与 Adler-32 校验
- gzip header 解析，可跳过 FEXTRA、FNAME、FCOMMENT、FHCRC 字段
- gzip CRC32 与原始长度校验
- hash-chain LZ77 匹配（64 候选、32 KiB 窗口）与 literal/match token 化
- 长度受限动态 Huffman 编码（15 位 literal/distance 树、7 位 code-length 树、code-length RLE）
- stored、fixed-Huffman、dynamic-Huffman raw DEFLATE 编码，自动选择最小块
- 确定性输出；zlib/gzip 打包
- zlib/gzip 打包并生成 Adler-32、CRC32、ISIZE 尾部
- 内置资源清单与测试夹具

压缩器保证确定性、正确性与互操作性（已用 zlib/Python 交叉验证），在 stored、fixed-Huffman、dynamic-Huffman 中自动选择最小块；不是穷举最优解析器，不支持预置字典。ZIP method 8 文件写入由 `wang-archive` 提供。

## 用法

```wang
import deflate;

const raw = deflate.InflateRaw(compressedHex, -1);
if (!raw.Ok) {
    Panic(raw.Error);
}

const z = deflate.InflateZlib(zlibHex);
const g = deflate.InflateGzip(gzipHex);

const rawPacked = deflate.CompressRaw(plainHex);
const zlibPacked = deflate.PackZlib(plainHex);
const gzipPacked = deflate.PackGzip(plainHex);
```

`InflateRaw` 的第二个参数是期望解压字节数；未知长度传 `-1`。返回的 `Hex` 是解压后的小写 hex，`ConsumedBytes` 是压缩流消耗字节数。

## 资源目录

- 默认资源清单：`src/resources/manifest.json`
- 清单与夹具校验：`src/Resources.wang`
- 测试资源：`tests/resources/`
- 资源测试：`tests/Resources.test.wang`

夹具覆盖动态 Huffman、固定 Huffman、stored、zlib、gzip、期望明文 hex，以及故意损坏 CRC 的 gzip。

## 测试

```bash
wang test tests/Deflate.test.wang
wang test tests/Resources.test.wang
wang test --native tests/Deflate.test.wang
wang test --native tests/Resources.test.wang
```

## 许可证

MIT，详见 [LICENSE](LICENSE)。
