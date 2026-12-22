# 编辑器 Linux 文件元数据

`Host.wang` 在小端 Linux x64 和 arm64 上使用 [statx(2)](https://man7.org/linux/man-pages/man2/statx.2.html)。目标环境为 glibc，需有 `libc.so.6`、`libdl.so.2` 和可用的 `statx`。Linux 4.11 引入系统调用，glibc 2.28 提供包装函数。此改动没有启用新的默认平台。

按 [Linux 6.12 UAPI](https://github.com/torvalds/linux/blob/v6.12/include/uapi/linux/stat.h) 分配 256 字节。使用 [AT_FDCWD 与 AT_SYMLINK_NOFOLLOW](https://github.com/torvalds/linux/blob/v6.12/include/uapi/linux/fcntl.h)，查询末段链接本身。请求和验证掩码均为 `0x345`，允许返回额外字段。

| 字段 | 字节偏移 | 处理 |
| --- | ---: | --- |
| stx_mode | 28 | 取高四位区分目录、文件、软链接和其他类型 |
| stx_nlink | 16 | 无符号 32 位，仅单硬链接文件产生监视版本 |
| stx_size | 40 | 必须能表示为非负 int64 |
| stx_mtime | 112、120 | 秒和纳秒分别读 64、32 位，拒绝超出 int64 纳秒范围 |
| stx_ino | 32 | 保留 64 位标识，与时间和长度共同识别文件替换 |

使用 [dlsym](https://man7.org/linux/man-pages/man3/dlsym.3.html) 查询进程已加载的符号。游标在打开目录时保留函数地址，逐项读取不重新加载库。`LStatKind` 在缺符号、ENOSYS、EOPNOTSUPP、缺字段或值越界时返回 `unsupported: ...`，仅 ENOENT 返回 `missing`。其余 Linux 查询错误带 errno。版本读取失败返回空串。目录项读失败时跳过该项。macOS 保持 Darwin lstat，Windows 保持现有宿主分支。

## 无窗口复验

在仓库根目录使用已准备好锁定 GUI 缓存的 pwsh 7。样本只在受管临时目录中生成。

```powershell
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
$run = New-BeRunCache
$dir = $null
try {
    $dir = [IO.Directory]::CreateDirectory("$($run.FullName)/目录").FullName
    foreach ($name in 'ordinary','another','source') {
        [IO.File]::WriteAllText("$dir/$name",'hello')
        [IO.File]::SetLastWriteTimeUtc("$dir/$name",[DateTimeOffset]::FromUnixTimeSeconds(1700000000).UtcDateTime)
    }
    $null = New-Item -ItemType HardLink -Path "$dir/linked" -Target "$dir/source"
    $null = [IO.File]::CreateSymbolicLink("$dir/alias",'ordinary')
    Push-Location editor
    try {
        $src = 'tests/HostMetadataProbe.wang'
        Invoke-BeProcess $wang @('check',$src,'--ownership') 60 -SlotWaitSeconds 30
        Invoke-BeProcess $wang @('run',$src,'--',$dir) 90 -SlotWaitSeconds 30
        $out = "$($run.FullName)/out"
        Invoke-BeProcess $wang @('build-bin',$src,'--backend','native','--no-plugins','-o',$out) 180 -SlotWaitSeconds 30
        Invoke-BeProcess "$out/BlackEngine-Editor" @($dir) 60 -SlotWaitSeconds 30
    } finally { Pop-Location }
} finally {
    if ($dir) {
        [IO.File]::Delete("$dir/alias")
        [IO.File]::Delete("$dir/linked")
    }
    Close-BeRunCache $run
}
```

2026-12-23 macOS M4，Wang Release SHA-256 `34E528581AFFD17634AEDD852C0F0611464FC35A9F129D60D2B53010D896DF4C`。先复现缺失解码函数，修复后严格所有权通过，VM 和 native 均通过。合成记录覆盖三种类型、无符号链接计数、超过 4 GiB 的长度、五个缺字段分支、时间戳上下界和保留字。真实 macOS 目录覆盖同大小同时间的不同文件、软链接、硬链接、缺失项和游标。Linux x64、arm64 的实际调用与缺能力环境、Windows 均未验证。
