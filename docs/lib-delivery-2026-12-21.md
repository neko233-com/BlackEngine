# Wang 二方库落地交付清单（2026-12-21）

## 本轮新增/升级的可核验交付

| 库 | 版本 | 新增能力 | 验证 |
| --- | --- | --- | --- |
| wang-archive | v0.9.0 `a466d92` | `src/Zstd.wang` raw/RLE 帧读写；`src/Brotli.wang` RFC 7932 uncompressed meta-block 流读写；`src/Xz.wang` LZMA2 未压缩 chunk 容器；WinZip AES AE-2 读写；资源清单/README 中英文同步 | Archive VM/native 12/12；Zstd writer 经 `zstd -d` 验证；Brotli writer 经 `brotli -d` 验证 |
| wang-grpc | v0.5.0 `71d0ca3` | `src/Connection.wang` HTTP/2 连接/流控状态机；`src/Transport.wang` h2c TCP unary 真实传输（preface/SETTINGS/HEADERS/DATA/trailers/PING/WINDOW_UPDATE/RST/GOAWAY）；HPACK+Huffman | Grpc VM/native 6/6；本机 TCP 回环服务端实测 `live_h2c_unary` 通过（响应 DATA `00000000026869`，grpc-status 0） |
| wang-office | v0.7.0 `6cff092` | DOCX/XLSX/PPTX 读写、公式源码与求值、样式/富文本/图表/透视表、媒体提取 | Office 自有测试 + 根资源验证 |
| wang-av | v0.3.0 `f684901` | WAV PCM16、重采样、MP4/ADTS 头、AAC ASC/ADTS 帧、H.264 Annex-B/AVCC/SPS/PPS | Av 测试 VM/native |
| wang-ocr | v0.3.0 `4e9f73f` | 灰度/Otsu/阈值/连通域/阅读序 + 5x7 字模分类 + presets 资源 | Ocr 测试 VM/native |
| wwise-wang | v0.3.0 `b3272aa` | WEM RIFF/RIFX、BNK 块、FNV-1 short ID、资源校验 | Wwise 测试 VM/native |
| wang-crypto | v0.2.0 | AES-128/192/256、HKDF、PBKDF2、常量时间比较 | Crypto 测试 VM/native |
| wang-deflate | v0.3.0 `6288798` | DEFLATE stored/fixed/dynamic、zlib/gzip 打包与校验 | Deflate 测试 VM/native |

## BlackEngine vendoring 同步

- 最新提交：`aae775f`（origin/main），已将上述库源码、`README.md`、`README-CN.md`、`src/resources/`、`tests/resources/` 同步到 `packages/`。
- 根 `wang.toml` 增加 `crypto = { path = "packages/wang-crypto" }`，`tests/SharedLibraries.test.wang` 增加 Zstd/XZ/Brotli/HTTP2 连接状态机断言。
- 根共享库测试：VM 7/7、native 7/7。
- 文档：`docs/official-libraries.md` 已更新版本、commit、能力与验证记录。

## 复现命令

```bash
W=/Users/solarisneko/Desktop/Code/Wang-Projects/wang/target/release/wang
cd /Users/solarisneko/Desktop/Code/Wang-Projects/wang/libraries/wang-archive
$W test tests/Archive.test.wang && $W test --native tests/Archive.test.wang
cd /Users/solarisneko/Desktop/Code/Wang-Projects/wang-grpc
$W test tests/Grpc.test.wang && $W test --native tests/Grpc.test.wang
cd /Users/solarisneko/Desktop/Code/Wang-Projects/BlackEngine-sync2
$W test tests/SharedLibraries.test.wang && $W test --native tests/SharedLibraries.test.wang
```
