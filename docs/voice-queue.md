# 远端语音抖动缓冲

[VoiceQueue.wang](../src/audio/VoiceQueue.wang) 接收各玩家已经解码的 **48 kHz 单声道 PCM16**，按扩展包序号重排，再按播放节奏投递至 [Duplex](audio-duplex.md)。每个样本由一个 `int64` 承载。队列不读取时钟、不创建线程、不访问麦克风。网络收发、解码、采样率转换和授权由宿主管理。

使用房间授权和按键通话的项目可直接接入 [VoiceSession.wang](../src/audio/VoiceSession.wang)。该模块在 `Receive` 和 `Mix` 时分别核对授权，代次变化时重建绑定。会话已负责投递和混音，不要再对同一输入调用下文的独立队列流程。

## 每 10 毫秒混音一次

以下示例使用相对于 `src/tools/` 的导入路径。每个包含 480 个样本，每人分配 8 个包槽位，目标预缓冲为 3 包。将网络回调得到的数据交给宿主，按顺序在同一线程执行收包和混音。

```wang
import "../audio/VoiceQueue.wang" as voice;
import "../audio/Duplex.wang" as duplex;
import "../../packages/blackengine-audio-runtime/src/AudioSystem.wang" as audio;
@Version("1")

fn main(){
    const system=audio.AudioNew(16,480);
    const host=duplex.Create(4,1920,480);
    const q=voice.Create(host,4,480,8,3);
    Assert(!q.closed);
    const h=voice.Open(q,42);
    Assert(h>0);
    const packet:List<int64> = List.New();
    while(packet.Len()<480){packet.Push(0);}
    Assert(voice.Submit(q,h,11,packet));
    Assert(voice.Submit(q,h,10,packet));
    Assert(voice.Submit(q,h,12,packet));
    AssertEq(voice.PumpAll(q),1);
    const output=duplex.Mix(host,system,480);
    AssertEq(output.Len(),1920);
    AssertEq(voice.Stats(q,h).played,1);
    voice.Dispose(q);
    duplex.Dispose(host);
}
```

每次混音前执行一次 `PumpAll(q)`，或对需要的每个句柄分别执行一次 `Pump(q,h)`。随后调用一次 `duplex.Mix`，让所有来源共同参与混音、说话检测和背景音乐压低。混音块大小可等于包帧数或取其正整数因数，并且不能超过 Duplex 的 `block` 或 AudioSystem 的 `max_frames`。例如 960 帧的语音包可用两个 480 帧的混音块消费。

## 缓冲与时序

- `Create(host,peers,frames,window,prefill)` 预分配所有包及一块共用的静音和淡出缓冲。最多 32 人，每包 1 至 4096 帧且不超过宿主单路环容量。窗口为 2 至 64 包，预缓冲为 1 至窗口大小。包槽位的总样本数不能超过 1048576。配置无效时 `q.closed` 为真。
- `submit(q,h,seq,pcm)` 在成功时复制一整个包。调用者可立即复用源列表。包长必须恰好为 `frames`，样本须在 -32768 至 32767 之间。失败返回 `false`。序号按发送顺序逐包加一，可乱序抵达，取值范围为 0 至 9223372036854775806。短序号回绕需先在传输层还原为扩展序号。
- 收到首包后，队列允许更早的包在窗口内补到前面。累计达到预缓冲包数就开始播放。尚未达到时最多先输出 `prefill - 1` 个静音包，防止尾部不足一组时永久等待。开播后已过播放期限的包不会追回。
- 同一序号只占一个槽位，重复包不会覆盖原样本。有待播包时，超出窗口的未来包会被拒绝。队列为空时，跨越整个窗口的新序号触发重新预缓冲，开销不随跳过的包数增长。
- 首次丢包时将上个包的最后一个样本在一包内线性衰减到零。后续丢包填零。连续丢失达到窗口长度后进入等待，暂停推进序号和丢包计数。下一有效包将触发重同步。
- `Pump(q,h)` 成功返回写入的帧数，包含静音或淡出包。被静音或宿主尚未消费完上一包时返回 0，不推进播放期限。无效句柄返回 -1。`PumpAll(q)` 返回本次成功写入的输入路数。

## 句柄、静音与重新授权

| 调用 | 行为 |
| --- | --- |
| `Open(q,source)` | 以唯一正数来源 ID 打开远端 `voice` 输入。返回宿主代际句柄，失败返回 0 |
| `Attach(q,h)` | 借用已有的远端 `voice` 句柄。拒绝本机麦克风、其他轨道、重复绑定和失效句柄 |
| `Detach(q,h)` | 擦除预缓冲并解绑，保留宿主句柄。原本由队列创建的句柄转交调用方关闭 |
| `Close(q,h)` | 解除绑定，只关闭由该队列打开的宿主句柄 |
| `Dispose(q)` | 清空队列并关闭所有自有句柄，保留外部借用句柄和 Duplex 宿主。可重复调用 |

每个宿主句柄只交给一个写入方。不要让其他队列或代码同时向同一句柄写入。已关闭的宿主句柄不能用于复用后的槽位。投递或播放时发现句柄失效，队列会释放对应槽位。

`Flush(q,h)` 清除待播样本、预热和淡出状态，保留统计及序号下界。下界至少为已接收最高序号加一，且不会退回已过的播放期限。清除操作无法撤回已经写入 Duplex 的样本。需要同时清除两层时使用 `SetInput(q,h,gain,threshold,true)` 或 `SetTrack(q,gain,true)`，后者会静音整个宿主的 `voice` 轨。参数范围与 Duplex 相同。静音期间送入的有效包会被丢弃，同时推进序号下界，解除静音后不会补播。

队列内的序号检查只在当前绑定期有效。外层应对每包保留收到时的授权代次，在投递和播放前分别确认授权仍然有效。撤销权限时立即清空预缓冲并让宿主静音。重新授权、重连或发送端重置序号时，先隔离前一代的在途数据，再解绑并重新绑定。仅靠序号无法判断从未到达过的旧授权数据。远端输入无法通过 `duplex.NetworkSample` 转发给其他人。

## 诊断

`Stats(q,h)` 返回复用的实时统计对象。无效句柄的 `handle` 为 0。不要写入对象或在句柄释放后继续使用同一引用。需要历史数据时先复制读数。

| 字段 | 计量方式 |
| --- | --- |
| `buffered`、`accepted`、`played` | 当前待播包数、累计接收包数、已投递给宿主的实际语音包数 |
| `reordered`、`duplicate`、`late`、`ahead` | 接受的乱序包、窗口内重复包、过期包、超前被拒包 |
| `invalid`、`discarded` | 非法序号或 PCM 包数、因清空或静音丢弃的包数 |
| `lost`、`concealed`、`silence` | 已到播放期限的缺包数、用淡出替代的包数、填零包数。填零包含预缓冲与空闲等待 |
| `resyncs`、`blocked` | 重新预缓冲次数、上个包尚未消费完而跳过的投递次数 |

`q.active` 是已绑定路数，`q.rejected` 累计记录打开或绑定失败、拒收包和无效投递。Duplex 的 `missing` 和 `dropped` 以样本为单位，和队列的包计数分别统计。

## 回归测试

在仓库根目录通过 PowerShell 7.7 及以上版本运行。测试使用合成样本，不采集真实语音。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/VoiceQueue.test.wang','--strict') 120
Invoke-BeProcess $wang @('test','tests/VoiceQueue.test.wang','--strict','--native') 120
```
