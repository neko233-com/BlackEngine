# wang-deflate

[English](README.md) | 简体中文

纯 Wang 实现的 **raw DEFLATE（RFC 1951）**、**zlib（RFC 1950）** 和 **gzip（RFC 1952）** 解压库。

`wang-deflate` 是 Wang 生态二方库，输入输出均为小写十六进制字节串，并通过 [`wang-crc`](https://github.com/neko233-com/wang-crc) 校验 zlib Adler-32 与 gzip CRC32/ISIZE 尾部。

## 当前能力

v0.1.0 只实现解压方向：

- stored、固定 Huffman、动态 Huffman DEFLATE block
- LZ77 length/distance 复制，包括重叠回溯复制
- zlib header 与 Adler-32 校验
- gzip header 解析，可跳过 FEXTRA、FNAME、FCOMMENT、FHCRC 字段
- gzip CRC32 与原始长度校验
- 内置资源清单与测试夹具

尚未实现压缩器、gzip/zlib 写入、预置字典；ZIP method 8 由 `wang-archive` 接入。

## 用法

```wang
import deflate;

let raw = deflate.InflateRaw(compressedHex, -1);
if (!raw.Ok) {
    panic(raw.Error);
}

let z = deflate.InflateZlib(zlibHex);
let g = deflate.InflateGzip(gzipHex);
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
