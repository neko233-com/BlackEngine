# BlackEngine-LipSync

这个可选 Wang 包把单条人声的音量变成 0 到 1 的嘴部开合值。它接收 PCM16 数据块，或从短 WAV 预计算可跳转的开合轨道。基础包只用 Wang 标准库。每个说话角色使用独立的 `Driver`。

## 接入

以下项目与本包同级。实际路径相对调用方的 `wang.toml`。

```toml
[dependencies]
lipsync = { path = "../BlackEngine-LipSync" }
```

```wang
import lipsync;
@Version("1")

@Test
fn FirstWindow() {
    const d=lipsync.New();
    const cfg=lipsync.Defaults();
    cfg.windowMs=1;
    cfg.attackMs=0;
    Assert(d.Open(8000,1,cfg));
    const pcm=Bytes.New(16);
    var i:int32=1;
    while (i<16) {pcm[i]=128;i+=2;}
    Assert(d.Push(pcm,0,6));
    AssertEq(d.NextFrames(),5);
    Assert(d.Push(pcm,6,10));
    AssertEq(d.value,1.0);
    Assert(d.Finish());
    Assert(d.Tail(720));
    AssertEq(d.value,0.0);
}
```

## 实时语音

- `Open(rate,channels,cfg)` 接受 8000–384000 Hz、单声道或交错双声道的有符号小端 PCM16。一个音频帧包含所有声道在同一时刻的采样。成功时复制配置并重置。失败时读 `error`，旧流可继续。
- `Push(data,offset,length)` 的偏移和长度以字节计。长度必须是帧宽 2 或 4 的整数倍，允许 0，每次最多 1,048,576 帧。若网络包在一帧中间结束，请留到下一包凑齐。无效调用整块拒绝，已累计的能量和帧数保持原值。输入缓冲仅在调用期间借用。
- `frames` 是已接受的总帧数，`published` 是最近发布窗口的结束帧，`windows` 是窗口数。第 n 窗结束于 `floor(n × rate × windowMs / 1000)`。一次可送多窗，`rms` 与 `value` 只保留最新结果。需要逐窗取值时，每次送 `NextFrames()` 帧。
- `Finish()` 只发布一次不足整窗的尾部，随后拒绝新数据。`Tail(n)` 按新增的 n 个静音帧收尾。暂停时不送帧。`Reset()` 清空状态并保留当前连接格式。`Disconnect()` 立即闭嘴，重新 `Open` 才接受新数据。

每窗对所有声道的采样先平方再平均，最后开方并除以 32768，反相声道也能保留能量。小于或等于 `gate` 的目标开合为 0，大于或等于 `full` 为 1，中间线性映射。平滑按实际窗长限制开合变化量。

| 配置 | 默认值 | 范围 |
| --- | --- | --- |
| `windowMs` | 10 | 1–100 ms |
| `gate`、`full` | 0.015、0.30 | 0 ≤ gate < full ≤ 1 |
| `attackMs`、`releaseMs` | 30、90 | 0–2000 ms 全幅变化时间，0 为立即到位 |

## 离线对白与参数混合

`const track=lipsync.ReadWav(wavBytes,cfg);` 复用 `wav.inspect_pcm16`。先检查 `track.ok`，失败时读 `track.error`。只接受非空 PCM16 WAV，拒绝压缩音频和损坏容器。上限为 64 MiB、256 个 RIFF 块、16,777,216 帧、65,536 窗。更长音频可在项目中解码并分块送给 `Driver`。

将从台词开头累计**实际播放**的音频帧数传给 `track.AtFrame(frame)`。首窗结束前为 0，之后取已完成窗口的开合值。播放完毕后继续传入经过的帧数即可收尾。暂停时复用同一游标，拖动时直接重采样。解码器预读量或画面帧数会使口型错位。

`Mix(base,opening,weight)` 在原动作与口型之间线性混合。三个输入均要求 0 到 1，无效返回 -1。每次用原动作重新求值。参见[独立 Live2D 示例](examples/live2d/src/Blend.wang)和[调用测试](examples/live2d/tests/Blend.test.wang)。它读取模型声明的 `lipSync` 参数，使用分开的原动作和输出状态，保留其他参数。应由调用方确认每个参数均表示同方向的归一化开合度。

## 本地验证

在 BlackEngine 根目录使用 pwsh 7 执行。示例只通过相对路径依赖本包和同级 BlackEngine-Live2D。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
$cache=Join-Path $PWD "build/native-tests"
foreach ($path in @("packages/BlackEngine-LipSync","packages/BlackEngine-LipSync/examples/live2d")) {
    Push-Location $path
    try {
        $test=if ($path.EndsWith("live2d")) {"tests/Blend.test.wang"} else {"tests/LipSync.test.wang"}
        Invoke-BeProcess $w @("check",$test,"--ownership") 50
        Invoke-BeProcess $w @("test",$test,"--strict") 90
        Invoke-BeProcess $w @("test",$test,"--strict","--native","--native-cache-dir",$cache) 90
    } finally { Pop-Location }
}
```

macOS 的 VM 与 native 各通过 8 个基础包测试和 2 个联测。测试使用生成的 PCM、标准库编码的 WAV 和原创动作数据。背景音乐、噪声和直流偏置也会影响开合，推荐单独的人声轨。没有音素识别、录音设备、播放后端或 Cubism Core 依赖。实体音频延迟、角色渲染、Windows、Linux 与移动端未验证。
