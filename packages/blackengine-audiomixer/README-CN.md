# BlackEngine-AudioMixer

[English](README.md) | **中文**

BlackEngine 音频总线混音器：父子层级、0..100 整数音量、静音与独奏、防环重挂父节点、有效音量计算、事件与 JSON 配置。

属于 `BlackEngine-*` 游戏引擎专属库家族。JSON 解析与资源校验依赖 `wang-json`（`wjson`）。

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
│   ├── Resources.wang    # manifest/config 校验（wjson）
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
