# 业务模块按需启用

`src/business/Modules.wang` 提供会话级工厂。每个编辑器预览、游戏实例或测试都可持有独立会话。默认五个模块全关，只创建选项和空集合。通用入口没有 Windows FFI、显卡探测、设备访问或后台线程。

| 选项名 | 启用后取得的对象 | 默认容量 |
| --- | --- | --- |
| `events` | `Bus(s)` 同步事件总线 | 16 个通道，128 个监听，4 层嵌套 |
| `auto_reference` | `Registry(s)` 组件表，`Reference(s,owner)` 按实体复用引用组件 | 首次获取时创建该实体的引用组件 |
| `config_reload` | `Database(s)` 已允许按版本更新的配置库 | 空库，外部提供表内容和版本 |
| `audio` | `Stream(s)` 输入环和 `Mixer(s)` 混音器 | 4 路，每路 2048 帧，每块 256 帧，16 个声音 |
| `spine_gpu` | 宿主传入的 `SpineProvider` | 必须指定后端和资源计划 |

## 启动与关闭

从 `src/tools/` 编写入口的最小示例

```wang
import "../business/Modules.wang" as services;
import "../business/Events.wang" as events;
@Version("1")

fn main(){
    const o=services.Options();
    Assert(services.SetEnabled(o,"events",true));
    o.channels=2;o.listeners=8;o.depth=2;
    const s=services.Open(o);
    if(!s.running){Panic(s.failed_module+" "+s.error);}
    const b=services.Bus(s);
    const handle=events.Subscribe(b,0,4,7);
    services.Close(s);
    Assert(handle>0 && b.closed);
}
```

可以通过 `SetEnabled(o,name,on)` 从界面或配置写入同名选项，未知名称返回 `false`。修改选项只影响下一次 `Open`。仅对启用的服务检查容量。初始化失败时，工厂按逆序释放本次已取得的资源，并保留 `failed_module` 和 `error`。同一会话可重复调用 `Close`。

可选调用先用 `Enabled(s,name)` 判断。诊断界面使用 `Status(s,name)` 区分运行中 `running`、未选择 `off`、初始化失败 `failed`、底层服务已不可用 `unavailable`、会话已关闭 `closed` 和无此选项 `unknown`。访问未运行的服务会显式报错。宿主只在会话运行时借用对象，不直接改动会话的集合或替换工厂管理的引用组件。关闭前停止生产者和消费者，在同一线程串行完成释放。

## 业务链路

[集成测试](../tests/BusinessModules.test.wang) 中的 `hot_reloaded_cue_routes_a_camera_and_audio_together` 将表 `Cues` 从版本 1 更新到 2。实体 4 接到 `focus` 事件后，按别名找到实体 9 的相机，将视野改为 72 度，并从同一条配置读取振幅 64，写入音效轨，验证两帧立体声输出。关闭后事件总线和音频输入失效，热重载与引用组件停用，组件表清空。

音频输入由宿主提供 48 kHz 单声道 PCM16，`duplex.Mix` 返回复用的立体声字节缓冲区。麦克风本地监听和网络发送须分别显式启用，工厂不会打开录音设备或连接网络。

## 显式接入 Spine GPU

仅在 Windows x64 原生入口引入 `../business/SpineGpu.wang` 和 `../business/SpineProvider.wang`。准备好骨架和图集后，在创建会话前注册后端。以下片段使用别名 `gpu`、`adapter` 和 `services`。

```wang
const plan=gpu.Prepare(skeleton,sheet,256);
const backend=adapter.Provider(plan);
const o=services.Options();
services.ProvideSpine(o,backend);
o.spine_gpu=true;
const s=services.Open(o);
if(!s.running){Panic(s.failed_module+" "+s.error);}
const device=backend.Device();
gpu.Reset(device);
const ok=gpu.PushPose(device,pose,0.0,0.0) && gpu.Dispatch(device);
const error=device.error;
services.Close(s);
if(!ok){Panic(error);}
```

骨骼姿态应先更新世界变换，坐标须在关闭会话前读取。一个后端同时只供一个会话使用。缺少后端、重复占用或驱动初始化失败会明确报错。其他宿主实现 `SpineProvider` 时，`Acquire()` 以空串表示成功，失败时自行撤销部分初始化并返回原因。`Live()` 表示资源可用，工厂仅对取得所有权的后端调用 `Release()`。硬件验证与限制见 [Spine GPU](spine-gpu.md)。

## 验证

在仓库根目录用 pwsh 7.7+ 运行

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/BusinessModules.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','tests/BusinessModules.test.wang','-j','1','--native') 300
```

测试用生命周期探针验证设备所有权，无需显卡。真实 WGL 计算由独立硬件基准验证。

## 文本类二方服务（同样默认关闭）

剧情向和大文本项目还需要本地化、存档、剧本和逻辑骨架。这四个是**引擎二方库**：源码在 `src/business/`，不额外拉仓库，但和其他业务模块一样默认关闭、按需开启。文件名与符号都不带 `233` 后缀 —— `233` 只用于仓库外的第三方库。

| 选项名 | 启用后取得的对象 | 文件 |
| --- | --- | --- |
| `locale` | `Locale(s)` 本地化表（回退链 / 占位符 / 复数 / 覆盖率） | `Locale.wang` |
| `save` | `Saves(s)` 多槽位存档表（确定性文本 / Adler-32 / 逐级迁移） | `Save.wang` |
| `dialogue` | `Dialogue(s)` 已注入的剧本；`SetScript(s,sc)` 注入编译结果 | `Dialogue.wang` |
| `logic` | `Logic(s)` 模块注册表（配套主题总线 / 状态机 / 固定步长 / 确定性随机 / 命令队列 / ID 池） | `Logic.wang` |

```wang
import "../business/Modules.wang" as services;
import "../business/Dialogue.wang" as dlg;
@Version("1")

fn main(){
    const o=services.Options();
    o.locale=true;o.language="zh";
    o.save=true;o.dialogue=true;o.logic=true;
    const s=services.Open(o);
    // dialogue 在注入前是 unavailable，这是唯一需要 SetScript 的服务
    Assert(!services.SetScript(s,dlg.DlgCompile(":: a\n@go nowhere\n")));
    Assert(services.SetScript(s,dlg.DlgCompile(":: a\n你好。\n@end\n")));
    Assert(services.Status(s,"dialogue")=="running");
    services.Close(s);
}
```

约束：

- `dialogue` 的 `Status` 在注入合法剧本前返回 `unavailable`；`SetScript` 只接受 `ok` 的编译结果，失败不替换旧剧本。
- 四个服务都是纯数据，`Close` 直接丢弃句柄，不涉及设备、线程或文件句柄。
- 存档与本地化的落盘、读取仍由宿主决定路径（`fs` 或平台层），服务本身不做 IO。
- `SaveEncode`／`SaveDecode` 沿用 `WANGSV1`，读取越界的有符号整数会返回错误。`StorePut` 与 `StoreGet` 仍共享同一个 `Save`；移除槽位后，调用方已取得的对象仍可用。 [回归](../tests/BusinessSave.test.wang)
- 空键及含等号或换行的键，按 `i:=<转义字符数>:<转义键>=<值>` 或相同的 `s:` 形式保存。字符数按 Unicode 标量计算，读端先按长度取键，再检查分隔符和重复键。普通键的编码保持原有字节。带有此扩展记录的存档需使用支持它的读端。
- `language` 在 `Open` 之前设定，改它不影响已打开的会话。

第三方版本（额外能力、独立发版、独立测试）在同名仓库 `BlackEngine-Save` / `BlackEngine-Locale` / `BlackEngine-Dialogue` / `BlackEngine-Code-Framework` / `BlackEngine-Tween`；引擎内置版是它们的收敛子集，只保留游戏必需的 API 面。
