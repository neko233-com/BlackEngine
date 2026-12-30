# BlackEngine-AudioMixer

[English](README.md) | **中文**

BlackEngine 音频总线混音器：父子层级、0..100 整数音量、静音与独奏、防环重挂父节点、有效音量计算、事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`WangJson`）。

## 特性

- 总线定义：父节点、音量、静音与独奏状态（`AddBus`、`BusAt`、`BusCount`）
- `SetParent` 校验父节点存在并拒绝成环；`RemoveBus` 拒绝删除仍有子节点的总线
- `SetVolume` 校验 0..100；`SetMuted` / `SetSolo` / `AnySolo`
- `EffectiveVolume`：沿根到目标逐级相乘音量，路径任一总线静音则返回 0，并应用独奏语义（仅与独奏总线互为祖先/自身的总线可闻）
- `DrainEvents` 事件日志与 `LoadConfig` JSON 加载
- 默认资源位于 `src/resources/`，测试夹具位于 `tests/resources/`

## 目录结构

```
BlackEngine-AudioMixer/
├── wang.toml
├── LICENSE
├── README.md
├── README-CN.md
├── src/
│   ├── Lib.wang          # 运行时 API（入口）
│   ├── Resources.wang    # manifest/config 校验（WangJson）
│   └── resources/        # 库自带的默认资源
│       ├── manifest.json
│       └── default-mixer.json
└── tests/
    ├── AudioMixer.test.wang
    ├── Resources.test.wang
    ├── Fixture.test.wang
    └── resources/        # 仅测试用夹具（不随默认资源发布）
        └── sample-mixer.json
```

## API 概览

- `New`, `AddBus`, `FindBus`, `BusCount`, `BusAt`, `SetParent`, `RemoveBus`
- `SetVolume`, `SetMuted`, `SetSolo`, `AnySolo`, `EffectiveVolume`
- `DrainEvents`, `LoadConfig(mixer, json)`

## 资源与测试

- 默认资源：`src/resources/manifest.json`、`src/resources/default-mixer.json`；测试夹具：`tests/resources/sample-mixer.json`
- 测试：`AudioMixer.test.wang`（2）、`Resources.test.wang`（1）、`Fixture.test.wang`（1）
- 在库根目录执行：

```bash
wang test tests/AudioMixer.test.wang
wang test --native tests/AudioMixer.test.wang
```

## 许可证

见 `LICENSE`。


## Wang 1.0.11 规范源码验证

官方 Wang1.0.11 CWANG=0，Mac ARM64：严格所有权检查 141/4 无诊断，原有 4 个用例分别通过 Source/WBC/native；JSON 资源、字面量和注释不变。官方导入重构仅遇图范围拒绝后执行有边界的限定别名迁移，WangJson773cb30a 的 v3 锁离线保持不变。凭证 `d33c49f8173d00bf717a3e2332a6c16bba57bde8fa42d1fff5925c739a2be0a9`。独立命名安装聚合验证实际通过 [run52846812202](https://github.com/neko233-com/BlackEngine/actions/runs/52846812202)，strict172/6 与代表性 Source marker，准确共享选择器 `mono-audio-combat-v0.1.0`，实际 v3 锁59242dcd，凭证 `5bb0f74fe18650b3158f014f5708434140f380c0570761b8c9911b356afabbc1`。[稳定源码版0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/blackengine-audiomixer-v0.1.0) 指向完全相同的已验证源码，无单独组件 tag 重复运行声明。仅音频总线层级、音量、静音/独奏及 JSON 配置模型，不代表音频设备、PCM 或编解码器。
