# 业务模块按需启用

`src/business/modules.wang` 提供会话级工厂。每个编辑器预览、游戏实例或测试都可持有独立会话。默认五个模块全关，只创建选项和空集合。通用入口没有 Windows FFI、显卡探测、设备访问或后台线程。

| 选项名 | 启用后取得的对象 | 默认容量 |
| --- | --- | --- |
| `events` | `bus(s)` 同步事件总线 | 16 个通道，128 个监听，4 层嵌套 |
| `auto_reference` | `registry(s)` 组件表，`reference(s,owner)` 按实体复用引用组件 | 首次获取时创建该实体的引用组件 |
| `config_reload` | `database(s)` 已允许按版本更新的配置库 | 空库，外部提供表内容和版本 |
| `audio` | `stream(s)` 输入环和 `mixer(s)` 混音器 | 4 路，每路 2048 帧，每块 256 帧，16 个声音 |
| `spine_gpu` | 宿主传入的 `SpineProvider` | 必须指定后端和资源计划 |

## 启动与关闭

从 `src/tools/` 编写入口的最小示例

```wang
import "../business/modules.wang" as services;
import "../business/events.wang" as events;
@version("1")

fn main(){
    let o=services.options();
    o.events=true;
    o.channels=2;o.listeners=8;o.depth=2;
    let s=services.open(o);
    if(!s.running){Panic(s.failed_module+" "+s.error);}
    let b=services.bus(s);
    let handle=events.subscribe(b,0,4,7);
    services.close(s);
    Assert(handle>0 && b.closed);
}
```

可以通过 `set_enabled(o,name,on)` 从界面或配置写入同名选项，未知名称返回 `false`。修改选项只影响下一次 `open`。仅对启用的服务检查容量。初始化失败时，工厂按逆序释放本次已取得的资源，并保留 `failed_module` 和 `error`。同一会话可重复调用 `close`。

可选调用先用 `enabled(s,name)` 判断。诊断界面使用 `status(s,name)` 区分运行中 `running`、未选择 `off`、初始化失败 `failed`、底层服务已不可用 `unavailable`、会话已关闭 `closed` 和无此选项 `unknown`。访问未运行的服务会显式报错。宿主只在会话运行时借用对象，不直接改动会话的集合或替换工厂管理的引用组件。关闭前停止生产者和消费者，在同一线程串行完成释放。

## 业务链路

[集成测试](../tests/business_modules.test.wang) 中的 `hot_reloaded_cue_routes_a_camera_and_audio_together` 将表 `Cues` 从版本 1 更新到 2。实体 4 接到 `focus` 事件后，按别名找到实体 9 的相机，将视野改为 72 度，并从同一条配置读取振幅 64，写入音效轨，验证两帧立体声输出。关闭后事件总线和音频输入失效，热重载与引用组件停用，组件表清空。

音频输入由宿主提供 48 kHz 单声道 PCM16，`duplex.mix` 返回复用的立体声字节缓冲区。麦克风本地监听和网络发送须分别显式启用，工厂不会打开录音设备或连接网络。

## 显式接入 Spine GPU

仅在 Windows x64 原生入口引入 `../business/spine_gpu.wang` 和 `../business/spine_provider.wang`。准备好骨架和图集后，在创建会话前注册后端。以下片段使用别名 `gpu`、`adapter` 和 `services`。

```wang
let plan=gpu.prepare(skeleton,sheet,256);
let backend=adapter.provider(plan);
let o=services.options();
services.provide_spine(o,backend);
o.spine_gpu=true;
let s=services.open(o);
if(!s.running){Panic(s.failed_module+" "+s.error);}
let device=backend.device();
gpu.reset(device);
let ok=gpu.push_pose(device,pose,0.0,0.0) && gpu.dispatch(device);
let error=device.error;
services.close(s);
if(!ok){Panic(error);}
```

骨骼姿态应先更新世界变换，坐标须在关闭会话前读取。一个后端同时只供一个会话使用。缺少后端、重复占用或驱动初始化失败会明确报错。其他宿主实现 `SpineProvider` 时，`acquire()` 以空串表示成功，失败时自行撤销部分初始化并返回原因。`live()` 表示资源可用，工厂仅对取得所有权的后端调用 `release()`。硬件验证与限制见 [Spine GPU](spine-gpu.md)。

## 验证

在仓库根目录用 pwsh 7.7+ 运行

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
Invoke-BeProcess $wang @('test','tests/business_modules.test.wang','-j','1') 120
Invoke-BeProcess $wang @('test','tests/business_modules.test.wang','-j','1','--native') 300
```

测试用生命周期探针验证设备所有权，无需显卡。真实 WGL 计算由独立硬件基准验证。
