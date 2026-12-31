# 音频会话诊断快照

[Diagnostics.wang](../src/audio/Diagnostics.wang) 从 [voice_session.Session](../src/audio/VoiceSession.wang) 按需生成一份独立的 JSON 对象。宿主在同一条串行控制线程上调用，避开音频回调。每次快照都会创建 JSON 对象，不消耗待播放的包，不触发混音，也不取走待发送的语音。

## 生成快照

入口文件放在 `src/tools/` 时，下面的示例只使用合成 PCM。没有设备采集、播放或网络传输。

```wang
import "../audio/Duplex.wang" as duplex;
import "../../packages/blackengine-audio-runtime/src/AudioSystem.wang" as audio;
import "../audio/VoiceSession.wang" as session;
import "../audio/VoiceControls.wang" as voice;
import "../audio/Diagnostics.wang" as diagnostics;
@Version("1")

fn main(){
    const stream=duplex.Create(2,8,2);
    const mixer=audio.AudioNew(1,2);
    const s=session.Create(stream,1,2,4,1);
    const peer=session.Join(s,11,false);
    Assert(voice.Allow(s.room,peer,true));
    duplex.Metering(stream,true);
    const pcm:List<int64> = List.New();
    pcm.Push(100);pcm.Push(-200);
    Assert(session.Receive(s,peer,voice.Epoch(s.room,peer),1,pcm));
    session.Mix(s,mixer);
    const report=diagnostics.Snapshot(s);
    Io.Println(Json.Stringify(report));
    session.Dispose(s);
    duplex.Dispose(stream);
}
```

已有宿主可用 `SnapshotWithErrors(s,captureErrors,outputErrors)` 补充两个方向的累计设备错误次数。未接入的方向传 -1，其他负数也统一输出 -1。传入 0 表示该方向有统计且没有错误。普通 `Snapshot(s)` 两项均为 -1。函数不打开、枚举或探测设备。

## 字段和统计范围

`schema` 固定为 `blackengine.audio/1`。`closed` 和 `ducking` 是布尔值，`tracks` 是嵌套对象。其余字段均为整数。

| 字段 | 含义 |
| --- | --- |
| `rate` | 固定 48000 Hz |
| `block`、`frames` | 房间成功混音的块号和最近一块的帧数。混音失败后帧数归零 |
| `active` | 共享 Duplex 上已打开的输入总路数，包括背景音乐、音效、配音和语音 |
| `local`、`remote` | 当前会话有效的本机和远端语音输入数，含尚未授权的输入 |
| `muted` | 逐人静音或音量为零的人数，同一输入只计一次。未获授权和松开讲话键不单独算静音 |
| `sending` | 有焦点、已获授权且按住讲话键的本机输入数。静音环境也可能处于发送状态 |
| `talkers` | 最近一块通过语音门限的有效远端输入数，可能包含丢包补偿产生的短暂非零信号 |
| `ducking` | 最近一块是否触发了背景音乐压低，配音也可触发 |
| `queued` | 当前有效远端授权窗口中尚未播放的包数 |
| `lost`、`reordered`、`concealed` | 当前有效窗口累计的缺包、乱序到达和淡出补偿包数。撤权、换代、离开后旧窗口不再计入 |
| `rejected` | 会话和房间拒绝的操作总数。会话已记录的队列拒绝只计一次 |
| `dropped`、`missing` | 共享输入环溢出淘汰和缺样补零的累计单声道样本数，与网络缺包分别统计 |
| `clipped` | 共享流累计发生限幅的输出样本数，左右声道分别计数 |
| `captureErrors`、`outputErrors` | 宿主提供的采集与播放错误计数，缺省为 -1 |

`tracks` 固定包含 `bgm`、`sfx`、`narration`、`voice`、`master`。每项只有 `left` 和 `right` 两个整数，单位为 PCM16 样本幅值。四条分轨是混合后、主输出限幅前的绝对峰值，可大于 32768。`master` 是主输出限幅后的绝对峰值，范围为 0 至 32768。

电平默认关闭。调用 `duplex.Metering(stream,true)` 后从下一次成功混音开始测量。-1 表示电平不可用，包括未开启、上一块已失效、混音失败或会话已关闭。0 表示测量到静音。语音分轨只统计实际进入本地混音的语音，默认不监听的本机麦克风不会贡献电平。

会话、房间、队列或共享流关闭后，快照将 `closed` 设为真，`ducking` 设为假。保留采样率，设备错误和全部电平返回 -1，其余数字清零。已生成的快照独立保留调用时的状态，宿主决定其保留周期。

## 数据边界与验证

只导出固定字段的汇总数值，不导出姓名、来源 ID、设备标识、句柄、授权编号、错误原文或 PCM。输入授权和设备权限仍由宿主决定。快照不会自动保存到文件或上传。

## 联调与验证

在仓库根目录运行下列命令。首条使用临时 WAV 做离线回放，逐帧核对输出并测量 500 块报告的校验开销。第二条在临时工程里核对 F8、时间轴、快照 JSON 与命令行。第三条覆盖[会话测试](../tests/AudioDiagnostics.test.wang)和[电平测试](../tests/AudioMeters.test.wang)。

```powershell
pwsh -NoProfile -File ./tools/test-audio-monitor.ps1
pwsh -NoProfile -File ./editor/tools/test-editor-contract.ps1 -Units -Matrix
pwsh -NoProfile -File ./tools/be.ps1 test tests/AudioDiagnostics.test.wang
```

`be cui mix` 使用离线输入文件作为声源。每个立体声 BGM 或音效文件会占用两个硬声像音源，`active` 仍按一个文件统计。单独的 `Snapshot(s)` 仅统计 Duplex 输入。离线命令的 `sending` 表示模拟按键发言状态，没有向外发送数据。

查看[操作说明](../editor/docs/audio-monitor.md)了解输入路径、采样窗口和导出。单文件上限 32 MiB，合计 64 MiB。指定 `project` 后只替换约定的报告文件。既有 WAV 永不覆盖。报告与 WAV 分别提交，若另一进程在渲染期间改写报告，已生成的 WAV 保留，报告更新会报冲突。

本机解释器和原生后端均为 4/4 通过。测试覆盖真实混音、权限撤销、队列乱序和丢包、削波与关闭重置，未连接物理设备。
