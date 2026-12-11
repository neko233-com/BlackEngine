# 场景数据格式

两套格式并存，都是确定性的（同一 Doc 两次序列化逐字节相同）。

## 1. 行格式 v1（默认，零依赖）

实现：`src/editor/scene_io.wang`。固定行文本，`#` 注释，6 位定点小数。
优点：最小、启动快、AOT 无任何 builtin 依赖。
限制：名字不能含空格；扩展字段要改解析器。

## 2. YAML v1（人/agent 可读可编辑）

实现：`src/editor/scene_io_yaml.wang`。同一 Doc 模型，输出标准块 YAML：

```yaml
version: 1
ambient: 0.250000
light:
  dir: [-0.500000, -1.000000, -0.250000]
  color: 16777215
  intensity: 0.800000
  shadow: true
camera:
  position: [1.000000, 2.000000, 5.500000]
  target: [0.000000, 0.500000, 0.000000]
  up: [0.000000, 1.000000, 0.000000]
  fov: 50.000000
  near: 0.100000
  far: 1000.000000
entities:
  - id: 7
    name: "Big Cube"
    kind: cube
    visible: false
    position: [1.500000, -2.250000, 0.125000]
    rotation: [0.000000, 0.500000, 0.000000]
    scale: [2.000000, 1.000000, 1.000000]
    albedo: 1164993
entities: []
```

### 为什么不直接用 builtin yaml

Wang 的 `Yaml.Parse` 在解释器里是完整 serde_yaml，但 AOT 运行时只有一个“扁平一层对象”的最小解析器：
同一份嵌套 YAML 在 native 下会崩溃（实测 `0xc0000005`）。所以本模块写侧、读侧都是纯 Wang：
写侧固定 schema 直接拼文本；读侧只接受写侧产出的子集（缩进无关、按 section + key 分派）。
不依赖 `Yaml.Stringify`（AOT 未暴露）。

### 保证

| 项 | 状态 | 证据 |
|---|---|---|
| 往返字段无损（含带空格名字、负坐标、bool、albedo） | done | `tests/scene_yaml.test.wang` |
| save -> load -> save 字节一致 | done | 同上 |
| 同 Doc 双跑字节一致 | done | 同上 |
| 空实体表 `entities: []` | done | 同上 |
| 解释器 / native AOT 同结果 | done | `wang test tests\scene_yaml.test.wang --native` 4/4 |
| 编辑器 UI 接入 YAML 存读 | planned | 编辑器仍走行格式 |

### 性能

尚未做正式 benchmark。文本量约为行格式 2-3 倍，解析是单遍字符串扫描；需要数字时用
`scripts/bench.ps1` 的口径补测，未测不写数字。
