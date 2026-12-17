# 编辑器 PCM16 选段试听

[audio_player.wang](../src/audio_player.wang) 面向 Windows x64 原生编辑器，由 UI 线程持有一个 `Player`。初始化、浏览文件和切换选区都不会打开音频设备。宿主只在用户明确点击播放时传入授权。模块使用默认 WinMM 输出设备，不申请麦克风权限，不录音。

## 宿主接入

在视图初始化时创建一次 `let p=ap.player();`。以下函数只绑定到用户点击事件。源指针指向首个 PCM16LE 样本，须先由宿主验证文件格式、数据块大小和实际可读范围。

```wang
import "audio_player.wang" as ap;
@version("1")

fn play_clicked(p:ap.Player,pcm:ptr,channels:int64,rate:int64,total:int64,
                first:int64,endFrame:int64,looping:bool)->bool{
    return ap.play(p,pcm,channels,rate,total,first,endFrame,looping,true);
}
```

- 单声道或交错双声道，采样率为 8000 到 384000 Hz。所有下标按采样帧计。双声道一帧包含左、右两个 16 位样本。选段为 `[first,endFrame)`，从 0 起算，非空，且不超过 `total`。源总帧数最多 10¹²。
- 只有选段受 32 MiB 上限约束，单声道最多 16777216 帧，双声道最多 8388608 帧。`ap.validate(channels,rate,total,first,endFrame,consent)` 可无声检查参数，返回空字符串表示通过。裸指针不携带内存长度，调用者必须确保数据在整个 `play` 调用期间有效。
- `play` 只在开始时复制所选区域。返回后允许释放或替换源内存。每个播放器至多持有一块选段内存和 96 字节的头部工作区。驱动和系统缓冲另计。没有后台线程或等待循环。
- 宿主在正常 UI 更新中调用一次 `ap.poll(p)`，查看 `p.position` 更新绝对帧播放头。使用 `ap.pause(p)`、`ap.resume(p)`、`ap.set_loop(p,enabled)`、`ap.stop(p)` 控制试听。不要用紧循环等待播放结束。

## 状态和回收

| 事件 | 宿主可见状态 |
|---|---|
| 启动成功 | `active=true`，`paused=false`，`pending=false`，位置为起始帧 |
| 授权、参数或空指针检查失败 | 返回 `false` 并设置 `error`，保留原试听。通过检查后会先停止旧输出，再打开新设备 |
| 暂停 | `active=true` 且 `paused=true`。暂停达到 5 分钟后，下次轮询或恢复会报告超时并释放 |
| 自然结束 | `active=false`，位置为 `endFrame`，自动尝试释放 |
| 显式停止成功 | 清除两类错误，位置回到 `first`。重复停止安全 |
| 播放或位置查询失败 | `active=false`，`error` 保留失败步骤和可用的 WinMM 错误码，随后尝试释放 |
| 释放失败 | `active=false` 且 `pending=true`，`release_error` 指明失败阶段。剩余资源由原 `Player` 继续持有 |

播放头按 [waveOutGetPosition](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutgetposition) 实际返回的样本、字节或毫秒单位换算。遇到其他单位会报错并停止。循环按有限批次提交，目标每批最多 8 秒、最多 65535 次，超过 8 秒的选段每批完整播放一次。后续批次由轮询续接，批次边界可能有间隙。关闭循环用 [waveOutBreakLoop](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutbreakloop) 让当前轮播放至末尾。批次时长加 5 秒后仍未收到完成状态，轮询会报告超时并停止。

切换素材、关闭面板或退出前调用 `stop`。先用 [waveOutReset](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutreset) 收回排队中的缓冲，只有 [waveOutUnprepareHeader](https://learn.microsoft.com/en-us/windows/win32/api/mmeapi/nf-mmeapi-waveoutunprepareheader) 成功后才能释放已准备的内存。如果只有关闭设备失败，保留设备句柄供重试。

当 `pending=true` 时应保留原对象并继续由 UI 定时轮询。退避期间 `poll` 返回 `false`。连续失败时重试间隔从 100 毫秒递增，含初次失败最多尝试 8 次。`attempts>=8` 后停止主动调度，保留错误信息供用户查看，允许显式调用 `stop` 再试。释放成功后 `pending` 和 `release_error` 清空，先前的播放错误仍可通过 `error` 读取。若驱动持续拒绝归还缓冲，切勿强制释放指针或遗弃播放器。

## 静音验证

从仓库根目录用 PowerShell 7.7+ 执行 [audio_player.test.wang](../tests/audio_player.test.wang)。这些测试覆盖参数、无授权与空指针拒绝、空闲状态、计数换算、循环批次和重试门槛。测试不打开设备，实际发声、驱动延迟和设备错误恢复须在获准的 Windows 设备上另行验证。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','editor/tests/audio_player.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','editor/tests/audio_player.test.wang','--strict','--native') 120
```
