# 实时语音的按键讲话和逐人控制

[VoiceControls.wang](../src/audio/VoiceControls.wang) 管理同一条 [Duplex](audio-duplex.md) 上的本地麦克风和远端玩家。它处理 48 kHz 单声道 PCM16，复用现有混音器。设备权限、采集、编解码、身份认证和网络传输由宿主负责。加入房间不会打开麦克风。

## 最小示例

以下代码使用合成样本，导入路径相对于 `src/tools/`。本地玩家 11 按键发言，玩家 22 的声音按一半音量播放。立体声输出中不包含本机麦克风，待发送的单声道数据中不包含远端声音。

```wang
import "../../packages/blackengine-audio-runtime/src/AudioSystem.wang" as audio;
import "../audio/Duplex.wang" as duplex;
import "../audio/VoiceControls.wang" as voice;
@Version("1")

fn main(){
    const d=duplex.Create(2,4,2);
    const system=audio.AudioNew(1,2);
    const r=voice.Room(d);
    const mic=voice.Join(r,11,true);
    const peer=voice.Join(r,22,false);
    Assert(mic>0 && peer>0);
    Assert(voice.Allow(r,mic,true));
    Assert(voice.Allow(r,peer,true));
    Assert(voice.Volume(r,peer,16384));
    Assert(voice.Focus(r,true));
    Assert(voice.Key(r,mic,true));
    const grant=voice.Epoch(r,mic);
    const remote=voice.Epoch(r,peer);
    const pcm:List<int64> = List.New();
    const out:List<int64> = List.New();
    pcm.Push(120);pcm.Push(-120);
    AssertEq(voice.Write(r,mic,grant,1,pcm),2);
    AssertEq(voice.Write(r,peer,remote,1,pcm),2);
    const bytes=voice.Mix(r,system,2);
    AssertEq(bytes.Get(0),60);
    Assert(voice.Take(r,mic,grant,r.block,out));
    AssertEq(out.Get(0),120);
    Assert(voice.Key(r,mic,false));
    voice.Dispose(r);
    duplex.Dispose(d);
}
```

实际游戏可以从[业务模块工厂](business-modules.md) 借用 `services.Stream(session)` 和 `services.Mixer(session)`。按 10 毫秒处理时，每块为 480 帧。使用同一线程串行驱动输入、控制事件、混音和发送，复用输出列表。每个流只设一个混音消费者。

## 权限与输入事件

| 调用 | 效果 |
| --- | --- |
| `Join(r,owner,local)` | 来源 ID 必须为正，在整个流内唯一。成功返回正数代际句柄，失败返回 0。各路默认未授权 |
| `Allow(r,h,on)` | 单独控制某人的发言授权。撤权立即清空该路队列和最近的采样结果 |
| `Mute(r,h,on)` | 独立静音，不改变发言授权或已设音量。取消静音不会恢复被清空的音频 |
| `Volume(r,h,gain)` | Q15 范围 0 至 32768，影响本机发送或远端播放。0 关闭当前授权窗口并清空缓存 |
| `Focus(r,on)` | 初始没有焦点。失焦立即撤销所有本机发送，保持远端播放 |
| `Key(r,h,down)` | 仅本机可用。按下时必须已授权、未静音、音量非零且有焦点。松开立即停止发送 |
| `Speaking(r,h)` | 最近一次混音中该路有可用且通过混音器门限的语音 |
| `Leave(r,h)` | 关闭这一代句柄并擦除缓存。相同来源重新进入需要重新授权 |
| `Dispose(r)` | 可重复执行。只关闭本房间拥有的输入，保留背景音乐、音效和外部流 |

把真实按下和松开事件都交给 `Key`，窗口失焦时立即调用 `Focus(r,false)`。仍在按住时，恢复焦点、重新授权、恢复音量、解除静音或收到系统按键重复事件都不会自动开始发送。需要先确认松开，再接收新的按下事件。失焦期间漏掉松开时，应在恢复焦点后按实际物理键状态补齐松开事件。

## 防止旧数据进入新的发言窗口

1. 采集一块数据时记下句柄 `h` 和当时的 `Epoch(r,h)`。0 表示不可写。每次新发言窗口都产生新编号。不要在异步回调到达或旧数据出队时补填最新编号。
2. 顺序输入调用 `Write(r,h,grant,sequence,pcm)`。同一授权窗口内使用严格递增的正整数序号，允许跳号。过期句柄、旧授权、重复或倒序数据、空块和超容量块返回 -1，累计到 `r.rejected`。音轨静音时底层可返回 0。
3. 远端需要乱序处理时，使用 [VoiceSession.wang](../src/audio/VoiceSession.wang) 的 `Create`、`Join`、`Receive`、`Mix`、`Leave` 和 `Dispose`。控制事件传入 `session.room`。用 `Remote(r,owner)` 查询远端句柄，`Valid(r,h,grant)` 校验远端授权，不推进序号。会话在接收和混音时复核授权，分离旧的[抖动队列](../src/audio/VoiceQueue.wang)，对新授权重新建队。同一路只选择一种输入路径。
4. 使用 `Mix(r,system,frames)` 推进音频。返回值是混音器复用的交错小端立体声字节列表。成功时 `r.block` 加一。失败时返回空列表，并使上一次待发送结果失效。
5. 在下一次混音前调用 `Take(r,h,grant,block,out)`，每个本机句柄每块最多成功一次。仅发送返回 `true` 的内容。失败时会清空调用方提供的列表，远端声音、静音块和过期块均不可取。每个发送端应使用自己的输出列表，不能与混音器的列表共用。

授权编号和句柄只在所属房间与流内有意义。切换会话时清除旧的宿主队列和异步回调。撤权只能丢弃尚在本模块管理下的 PCM，宿主仍须停止采集、取消待发包并清理设备侧缓冲。已经交给外部设备或网络的数据无法撤回。不要绕过控制器直接操作对应的 Duplex 槽位或读取其网络采样。

## 验证

在仓库根目录使用 pwsh 7.7+。六个测试均使用合成 PCM，不需要麦克风、扬声器或网络。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/VoiceControls.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','tests/VoiceControls.test.wang','-j','1','--native') 300
```
