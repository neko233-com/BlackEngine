# 多路 PCM 输入与混音

[Duplex.wang](../src/audio/Duplex.wang) 接收宿主提供的 **48 kHz 单声道 PCM16**。每个样本用一个 `int64` 承载。处理完输入后，模块调用 [AudioMixOverlay](../packages/blackengine-audio-runtime/src/AudioSystem.wang) 与现有片段声部相加，最后统一限幅，输出交错的小端立体声字节。未启用该模块的项目仍可直接调用 `AudioMix`。

本模块不打开设备、不申请系统权限、不重采样，也不负责回声消除、编码或网络传输。宿主负责取得用户授权，并在同一线程上串行执行输入写入、混音和读取。跨线程采集须在宿主侧排队。

## 一次处理 10 毫秒

以下示例以 `src/tools/` 为相对导入目录，使用人工构造的静音输入。实际宿主每 10 毫秒送入 480 个样本。

```wang
import "../../packages/blackengine-audio-runtime/src/AudioSystem.wang" as audio;
import "../audio/Duplex.wang" as duplex;
@Version("1")

fn main() {
    const system=audio.AudioNew(16,480);
    const d=duplex.Create(4,4800,480);
    Assert(!d.closed);
    const mic=duplex.Open(d,1,"voice",true);
    const peer=duplex.Open(d,2,"voice",false);
    Assert(mic>0 && peer>0);
    Assert(duplex.SetInput(d,mic,32768,256,false));
    const pcm:List<int64> = List.New();
    while (pcm.Len()<480) {pcm.Push(0);}
    AssertEq(duplex.Write(d,mic,pcm),480);
    AssertEq(duplex.Write(d,peer,pcm),480);
    const output=duplex.Mix(d,system,480);
    AssertEq(output.Len(),1920);
    AssertEq(duplex.NetworkSample(d,mic,0),0);
    duplex.Close(d,mic);
    duplex.Close(d,peer);
    duplex.Dispose(d);
}
```

`Create(inputs, ring, block)` 预分配每路环形缓冲、最近一块的采样结果和混音累加区。输入路数为 1 至 32，单块为 1 至 4096 帧，每路环容量介于 `block` 与 96000 之间，所有环合计最多 1048576 个样本。配置非法时 `closed=true`。PCM16 表示样本数值范围，内存预算需按实际 Wang 列表存储计算。

## 来源与使用权限

- `Open(d, source, track, mic)` 要求正数且当前唯一的来源 ID，成功返回正数代际句柄。失败返回 0。旧句柄无法访问复用后的槽位。关闭一路会擦除该路环缓冲与采样结果。
- 麦克风只允许使用 `voice`，默认不在本地播放，也不允许网络读取。获得相应授权后，分别调用 `Monitor(d,h,true)` 与 `Transmit(d,h,true)`。二者独立生效，打开前缓存的声音不会补播或补发。撤销传送后，`network_sample` 立即返回 0。远端输入不能开启传送。
- 每次成功混音后，可用 `Sample(d,h,i)` 读取任意一路经增益和门限处理的单声道样本，供游戏内逻辑使用。对外发送仅使用 `NetworkSample(d,h,i)`，其结果不含其他玩家、配音或背景音乐。调用方须遵守用途约束，模块内共享对象不构成权限隔离边界。
- 样本索引从 0 开始，仅在最近一次成功混音的帧数内有效。过期句柄和越界索引返回 0。生成的立体声字节复用 `AudioSystem` 输出列表，需要留存时在下一次混音前复制。

## 音轨与信号处理

| 音轨 | 输入和混音行为 |
|---|---|
| `bgm` | 流式背景音乐及原混音器的 music 总线 2，同时受背景音乐压低系数影响 |
| `sfx` | 流式音效及原混音器的 sfx 总线 1 |
| `narration` | 配音，参与说话检测 |
| `voice` | 本地麦克风或远端语音，参与说话检测 |

`SetTrack(d,name,gain,muted)` 调整整轨，`SetInput(d,h,gain,threshold,muted)` 调整单路。增益使用 Q15，范围为 0 至 32768，32768 为原幅。静音清空对应输入的旧样本，静音期间写入返回 0。片段声部静音期间继续推进播放位置。原有总线增益保持不变。

`Energy(d,h)` 返回最近一块应用增益后的整数均方值。门限按 PCM 幅值设定，范围为 0 至 32768。非零信号的均方值达到门限平方时放行，否则整块静音。`Speaking(d,h)` 和 `d.talkers` 分别给出单路与同时活跃的语音、配音来源数量。仅有本地可听的语音或配音时，`d.ducking` 才为真。此时整块背景音乐乘以 `SetDuck(d,gain)` 指定的系数，默认 16384。当前按块切换，没有渐变包络。

## 过载与验收

- `Write` 返回已接收的样本数。单次输入超过环容量或句柄无效返回 -1。环空间不足时淘汰最旧样本，`d.dropped` 累计淘汰量。缺样补零并计入 `d.missing`。
- 输入超出 PCM16 范围会截断并计入 `d.limited`。混音只在声部和输入相加后削波，`d.clipped` 按左右声道分别累计削波样本数。
- 无效来源、超大写入及非法混音请求计入 `d.rejected`。混音帧数须为正且不超过 `block` 和 `system.max_frames`。无效混音返回空列表，不消耗输入。调用方应跳过该轮发送，避免重复使用旧采样结果。

在仓库根目录使用 PowerShell 7.7+ 验证定点计算、授权切换、并发说话、过载和原有混音行为。测试使用合成 PCM，不验证物理设备。

```powershell
#requires -Version 7.7
$ErrorActionPreference = 'Stop'
. ./scripts/guard.ps1
$wang = Get-Wang
foreach ($suite in 'audio_duplex','audio_system','audio_mixer') {
    $file = "tests/$suite.test.wang"
    Invoke-BeProcess $wang @('test',$file,'--strict') 120
    Invoke-BeProcess $wang @('test',$file,'--strict','--native') 120
}
```
