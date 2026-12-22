# 贴图首次解码对照

在 macOS arm64 使用本机 Wang debug 编译器 `3e9dd23f4bcd4bc37dd060635ac891679b3c6f88b27c7c7ff8d86af64c95d3ec` 构建 native。只修改 `packages/asset-library/src/Gzip.wang` 内 DEFLATE 匹配的回填循环。原检查仍先拒绝无效距离、越界输出及不符的窗口。短周期先逐字节补出至多 15 字节，再按原周期的整数倍回看，保证每个 16 字节读区间都在已生成前缀中。短拷贝和最后不足一包的部分保持逐字节前向复制。

## 测量

只读复制两张已有贴图到带租约的临时目录。用 `Invoke-BeBuildBin` 严格构建同一份临时测量入口，`Invoke-BeProcess` 单次限时 55 秒。每个新进程先处理 eye，再处理 cel。用 `Time.NowMs()` 在 `PngDecode.Decode` 内分别包住 `Inflate` 和 `Pixels`，计时结束后统计筛选类型并读回完整 RGBA。Inflate 包含 IDAT 拼接、zlib 解压和 Adler-32。Pixels 包含分配与像素重建。计时不含磁盘读取、容器预检、PNG 块 CRC、最终 RGBA 校验、窗口绘制或上传。仪表和贴图都已随临时目录移除。

| 进程顺序 | eye 解压 ms | eye 像素 ms | cel 解压 ms | cel 像素 ms |
|---|---:|---:|---:|---:|
| 原版 A | 67 | 52 | 826 | 778 |
| 改版 B | 23 | 51 | 327 | 753 |
| 改版 B | 23 | 52 | 326 | 758 |
| 原版 A | 65 | 52 | 798 | 768 |

首对逐图比较 `checksum.crc32(result.data)`，1024² RGBA8 的 eye 两次都为 `1426733439`，4096² RGB8 的 cel 两次都为 `2298838255`。第二对比较输出长度，分别为 4,194,304 和 67,108,864 字节。两对解压阶段都缩短，像素阶段未改。样本很小，未测完整编辑器首次打开、其他平台或硬件指令计数。

## 回归

在仓根对 `tests/PngDecode.test.wang`，在 `packages/asset-library` 对 `tests/Gzip.test.wang`，用同一守卫分别执行以下命令。两个文件的所有权检查都通过。Gzip 在 VM 与 native 各 7 项，PngDecode 各 6 项，零跳过。新增固定码向量由 `src/core/Deflate.wang` 在临时 Wang 小程序中生成，按独立周期公式逐字节比对。原有 PNG 错误顺序、CRC、滤波、长度与压缩检查继续生效。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$file = 'tests/PngDecode.test.wang'
Invoke-BeProcess $w @('check',$file,'--ownership') 40
Invoke-BeProcess $w @('test',$file,'--strict','--quiet','-j','1') 65
Invoke-BeProcess $w @('test',$file,'--strict','--quiet','-j','1','--native') 65
```
