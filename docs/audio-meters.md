# 双声道音频峰值

[Duplex](audio-duplex.md) 可以在每个混音块结束时提供五条轨道的左右声道采样峰值。默认关闭。启用计量不会打开设备，不会改变麦克风监听或发送权限，也不会额外推进音源。

## 接入

以下示例从 `src/tools/` 导入。先在混音线程读取数值，再用宿主已有的同步方式将十个整数交给 UI。调用方应串行执行输入写入、混音、计量读取和关闭。

```wang
import "../../packages/blackengine-audio-runtime/src/AudioSystem.wang" as audio;
import "../audio/Duplex.wang" as duplex;
@Version("1")

fn main(){
    const system=audio.AudioNew(8,480);
    const d=duplex.Create(2,960,480);
    duplex.Metering(d,true);
    const h=duplex.Open(d,42,"voice",false);
    const pcm:List<int64> = List.New();
    pcm.Push(640);pcm.Push(-1350);
    AssertEq(duplex.Write(d,h,pcm),2);
    const bytes=duplex.Mix(d,system,2);
    AssertEq(bytes.Len(),8);
    AssertEq(duplex.Peak(d,"voice",false),1350);
    AssertEq(duplex.Peak(d,"master",true),1350);
    duplex.Metering(d,false);
    duplex.Dispose(d);
}
```

`Peak(d,track,right)` 返回 `int64`。右声道传 `true`，左声道传 `false`。轨道名区分大小写。

| 轨道名 | 信号来源 |
| --- | --- |
| `bgm` | AudioSystem 的总线 2 和 Duplex 的音乐输入，含说话时的音乐衰减 |
| `sfx` | AudioSystem 的总线 1 和 Duplex 的音效输入 |
| `narration` | 可听的 Duplex 旁白输入 |
| `voice` | 可听的远端语音及已允许本地监听的麦克风输入 |
| `master` | 全部混音信号，包含直达总线 0 和 UI 总线 3，取最终 PCM16 限幅结果 |

## 读数含义

同一轨道在同一帧的信号按声道带符号相加，再取整个块内最大的绝对值。例如两个输入在同一帧分别为 30000 和 -29000，该帧对该轨峰值的贡献为 1000。不同帧之间不会抵消。轨道读数使用实际增益、静音、输入门限、监听许可、音乐衰减以及音源声像计算后的样本。只发送到网络的麦克风不会点亮输出电平。

- **-1** 表示没有有效读数，包括未启用、尚无成功混音、混音失败、轨道名无效或实例已销毁。切换开关、关闭输入、开始静音、变更麦克风监听或关闭发送也会立即作废旧读数。重复设置相同计量开关保持当前读数。
- **0** 表示该声道在最近一次有效混音块内完全静音。
- 主输出范围为 **0 至 32768**。正极限 32767，负极限 -32768 的绝对值为 32768。其他轨道保留限幅前的余量，可能高于 32768。绘制时可以单独标出超量，保留诊断原值。

每个块独立统计。若界面刷新速度低于混音频率，需要由宿主在两次界面刷新之间保留各声道最大值，并在读数失效时清除。直接调用 `audio.AudioMix` 不会更新 Duplex 的读数。

## 缓冲与底层接口

创建有效的 Duplex 实例时为计量预留 `4 × block + 10` 个 `int64` 槽位。开关、峰值累积与读取不新建容器。各帧的四轨临时样本在混音后擦除，避免短块复用长块残余。

[AudioMixOverlayMetered](../packages/blackengine-audio-runtime/src/AudioSystem.wang) 与原有 `AudioMixOverlay` 共用一次混音。参数依次为 `system, frames, mono, music_q15, sfx_q15, stems, peaks`。通常只需调用上层 `duplex.Mix`。自行接入时需遵循以下约定。

- `frames` 在 1 到 `system.max_frames` 之间，`mono` 至少包含这么多个已合成的单声道样本。两项增益范围为 0 至 32768。
- `stems` 至少包含 `4 × frames` 个值。每帧依次为音乐、音效、旁白、语音的已处理单声道贡献，取值符合 Duplex 的最多 32 路 PCM16 输入限制。该数据只用于测量，实际叠加使用 `mono`。
- `peaks` 为十个可写槽位，按上表轨道顺序、每轨先左后右排列。三个列表分别分配，不得与彼此、音源数据或输出缓冲共用。调用失败会返回空输出，调用方只应在输出恰好包含 `4 × frames` 个字节时发布读数。

回归用例见 [AudioMeters.test.wang](../tests/AudioMeters.test.wang)，覆盖声像和增益、相位抵消、限幅、授权变更、错误恢复以及开启前后 PCM 和统计一致性。
