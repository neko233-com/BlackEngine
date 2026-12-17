## Purpose

为本机编辑器提供与实际单人游戏成功呈现对应的性能和绘制数据。

## ADDED Requirements

### Requirement: Isolated bounded stream

Windows 工程玩家 SHALL 仅为已握手的嵌入式单人实例创建面向只读消费者的本地进程映射，按接口锁 §4.75 的固定布局发布。失败不得阻止游戏运行。

#### Scenario: Standalone or linked

- **WHEN** 无档案、未完成直接父子窗握手或正在联机
- **THEN** 不创建映射，不修改播放和联机协议

#### Scenario: Name collision

- **WHEN** 同名映射已存在或创建、映射失败
- **THEN** 不使用也不覆盖外部对象，继续游戏

#### Scenario: Reader falls behind

- **WHEN** 成功呈现超过 256 帧
- **THEN** 覆盖旧槽；写前公布负序号，完成后公布相同正序号，再更新最新帧号，读者可拒绝写入中或已覆盖的记录

### Requirement: Presented frame evidence

宿主 SHALL 只为成功交换的帧发布主线程各阶段耗时、呈现间隔、进程私有内存、视口、后端、绘制输入和累计逻辑步数。

#### Scenario: Visible game

- **WHEN** WGL 交换成功或 D3D12 呈现返回 S_OK
- **THEN** 记录一次实际主批次及其非空粒子实例数与投影空间；2D 每精灵 6 顶点、3D 使用实际主网格顶点数

#### Scenario: Paused step

- **WHEN** 暂停下持续绘制并放行一步
- **THEN** 成功呈现仍逐帧发布，挂载累计逻辑步只增加 1，恢复时不补算暂停时间

#### Scenario: Unsuccessful presentation

- **WHEN** 跳过绘制、遮挡返回非 S_OK 或设备移除重试
- **THEN** 不为无效尝试发布；重试成功仅记录最终一次批次，不重复累计

#### Scenario: Detach

- **WHEN** 编辑器脱离或玩家正常退出
- **THEN** 停止发布，标记映射失效并释放本端视图与句柄

### Requirement: Embedded frame pacing

The visible non-networked embedded player SHALL target a 60 Hz cadence using a local deadline, without changing global timer resolution or tying simulation to a fixed number of renders.

#### Scenario: Windows high resolution timer
- **WHEN** the player is hosted by an editor and the system accepts a high resolution waitable timer
- **THEN** use it to wait for the next deadline without a busy loop and discard missed deadlines after a stall

#### Scenario: Timer unavailable
- **WHEN** the high resolution timer cannot be used
- **THEN** keep the original deadline sleep without failing Play or changing input, pause or deterministic replay
