# BlackEngine-LipSync

这个可选 Wang 包把单条人声的音量变成 0 到 1 的嘴部开合值。它接收 PCM16 数据块，或从短 WAV 预计算可跳转的开合轨道。基础包只用 Wang 标准库。每个说话角色使用独立的 `Driver`。

## 接入

使用以下独立稳定核心 Git 包选择器。

```toml
[dependencies]
GameLipSync = { git_package = { origin = "https://github.com/neko233-com/BlackEngine", tag = "lipsync-core-v0.1.0", subdir = "packages/BlackEngine-LipSync" } }
```

```wang
import GameLipSync;
@Version("1")

@Test
fn FirstWindow() {
    const d=GameLipSync.New();
    const cfg=GameLipSync.Defaults();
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

`const track=GameLipSync.ReadWav(wavBytes,cfg);` 复用 `Wav.inspect_pcm16`。先检查 `track.ok`，失败时读 `track.error`。只接受非空 PCM16 WAV，拒绝压缩音频和损坏容器。上限为 64 MiB、256 个 RIFF 块、16,777,216 帧、65,536 窗。更长音频可在项目中解码并分块送给 `Driver`。

将从台词开头累计**实际播放**的音频帧数传给 `track.AtFrame(frame)`。首窗结束前为 0，之后取已完成窗口的开合值。播放完毕后继续传入经过的帧数即可收尾。暂停时复用同一游标，拖动时直接重采样。解码器预读量或画面帧数会使口型错位。

`Mix(base,opening,weight)` 在原动作与口型之间线性混合。三个输入均要求 0 到 1，无效返回 -1。每次用原动作重新求值。参见[独立 Live2D 示例](examples/live2d/src/Blend.wang)和[调用测试](examples/live2d/tests/Blend.test.wang)。它读取模型声明的 `lipSync` 参数，使用分开的原动作和输出状态，保留其他参数。应由调用方确认每个参数均表示同方向的归一化开合度。

## 历史本地验证（含未重新验收的链接示例）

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

历史 macOS 的 VM 与 native 各通过 8 个基础包测试和 2 个联测。测试使用生成的 PCM、标准库编码的 WAV 和原创动作数据。背景音乐、噪声和直流偏置也会影响开合，推荐单独的人声轨。没有音素识别、录音设备、播放后端或 Cubism Core 依赖。实体音频延迟、角色渲染、Windows、Linux 与移动端未验证。

## 当前 Wang1.0.11 纯核心验证

官方 Wang1.0.11 CWANG=0，Mac ARM64，严格所有权检查90/3 无诊断，原有8项纯核心合成用例 Source/WBC/native 各8/8；原始 1,048,578 字节容量边界和全部断言、注释、字面量、资源不变。官方语义导入迁移仅 `wav`→`Wav` 和测试 `lip`→`LipSync`，3个计划30个准确区间。官方 WAV 源码 `crates/wang-core/stdlib/Wav.wang` Git blob `d52fd74471d2c06dd578b9a5c8a6c4614ef81e66`，原有 inspect_pcm16/encode_pcm16 API 维持不变。实际凭证 `bc7d40b59e89e619d9d99ce9cd70f5d7e0843122206ab4babe8dcf84e3c31499`。独立命名核心源码分支安装实际通过 [修正后 run52855215691](https://github.com/neko233-com/BlackEngine/actions/runs/52855215691)，strict91/4 无诊断，代表性 Source marker，真实 v3 锁 `cfbc465dff0dcba7b34aff40cef2d044ab567708fa9bdda67927b7846442bf53`、凭证 `f24f6ee4c50452348e65c8f0c50d9459af7e9ab01afc864898bb0ad6f6fc52c9`。[稳定 core-only 源码0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/lipsync-core-v0.1.0) 指向完全相同的已验证分支源码786fba9e，无单独 tag 重复执行。初次 [run52854812966](https://github.com/neko233-com/BlackEngine/actions/runs/52854812966) 安装/严格检查通过，但调用测试错误期待窗口结束前第7帧已发布；仅修正调用断言7=0、8=0.5、9=0后通过，源码和原用例不变。先前未经证实的源码哈希报告不计入。Live2D 链接用例2项未运行、未改动；无真实录音、设备、音乐、音素识别或可见角色渲染验收。

当前仅核心命令（包根目录）：`wang check . --ownership --json`；`wang test tests/LipSync.test.wang --strict -j1 --result-json`，按需单独用 `--wbc` 或 `--native`。不运行链接示例。
