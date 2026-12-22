# wang-mmd

独立 Wang 库。入口为 `src/Mmd.wang` 和 `src/Vmd.wang`，只处理调用方传入的字节。读取时不访问纹理路径、不打开旁文件，也不执行材料备注、脚本或外部父级指令。

## 模型

`Mmd.Read(data:bytes) -> Model` 读取 PMX 2.0、PMX 2.1 和 PMD 1.0。先检查 `ok`，失败时 `error` 给出原因，返回空几何和骨架。

| 字段 | 使用约定 |
|---|---|
| `format`、`name` | `pmx` 或 `pmd`，以及模型名 |
| `positions`、`normals`、`uvs` | 原始左手坐标和 UV，每点分别 3、3、2 个浮点数 |
| `indices` | 按文件绕序排列的三角索引 |
| `materials` | 每段含 `name`、漫反射 `r/g/b/a`、`texture`、`count`。从上一段结束处连续读取 `count` 个索引。纹理索引为 -1 时无漫反射贴图 |
| `textures` | 外部名称，未经路径授权。由宿主另行校验并选择内容 |
| `bones` | 原始骨骼 ID 顺序，`parent` 为 -1 时是根骨。位置 `x/y/z` 是模型空间绑定位置，允许父节点晚于子节点 |
| `joints`、`weights` | 每点 4 个骨 ID 和 4 个对应权重。零权重的空槽以骨 ID 0 表示 |
| `sdefVertices`、`qdefVertices` | SDEF、QDEF 点数。读取其常规骨权重，未实现这两种专用形变算法 |

PMX 按头部选择 UTF-8 或 UTF-16LE。PMD 与 VMD 的定长字段保留 ASCII，并将非 ASCII 字节、多字节字符的尾字节、百分号和控制字符转义成 `%HH`。PMD 有非空英文扩展时优先用英文显示，`Bone.sourceName` 始终保留原始标签，便于精确绑定动作。

`LegacyName.Decode(label)` 将上述可逆标识解码为 Unicode。无效、截断或未分配的 CP932 编码返回空串。纯 Wang 分页表由[生成工具](tools/GenerateCp932.wang)使用本机代码页转换数据生成，运行时不调用系统解码器。11,280 个双字节组合中 9,604 个可解码，1,676 个未分配。不同的原始标识可能映射到同一字符，所以仍保留可逆标识。

模型输入上限 64 MiB，PMX 最多 500000 点，PMD 最多 65536 点，最多 1000000 个三角形，单个 PMX 文本字段上限 1 MiB。拒绝非有限浮点、无效权重、越界骨骼和面索引、父链循环、材料范围不完整、点线绘制及无法解释的尾部。普通几何、表情、显示组、IK 和物理附表按结构读取。只输出上述几何、漫反射、骨架和权重。附加 UV、环境贴图、描边、卡通着色、IK 解算、表情和物理模拟均不在本包的输出范围内。

## 动作

`Vmd.Read(data:bytes) -> Motion` 接受 `Vocaloid Motion Data 0002` 和旧版 `Vocaloid Motion Data file` 文件头。输入上限 64 MiB、250000 个骨骼关键帧、65536 条骨骼轨道。检查 `ok` 和 `error` 后使用 `name`、秒数 `duration` 与 `tracks`。轨道按首次出现顺序保存，`Track.keys` 按 `frame` 升序排列。拒绝同骨同帧重复记录、无骨骼关键帧的文件、零四元数、非有限关键帧和越界曲线控制点。

每个播放器复用一个 `Vmd.NewPose()` 返回值。调用 `pose.Sample(track,seconds)` 后，成功时读取局部位移增量 `x/y/z` 和单位四元数 `qx/qy/qz/qw`。帧号按每秒 30 帧换算。采样使用目标帧的四条三次贝塞尔曲线，分别控制三轴位移和最短弧四元数插值。非负时间在首尾关键帧外保持端点值，负数和非有限时间返回 `false`。调用方决定是否循环。仅按骨骼轨道计算时长。对表情、相机、灯光、自阴影和可见性/IK 记录检查边界并返回数量 `morphs/cameras/lights/shadows/ikFrames`，不采样这些通道。

## BlackEngine 中的骨骼绑定

引擎侧 `src/render/MmdMotion.wang` 消费这个包。使用 `MmdSkin.Import(data,images,false)` 取得可播放模型，`Preview` 只供静态查看。编辑器的 `MotionPreview` 负责骨骼采样，拒绝 SDEF/QDEF。检查器另按源槽号[绑定本地 PNG](../../docs/mmd-models.md#给模型添加漫反射-png)。运行时要在线性近似模式播放特殊蒙皮，调用方需明确传入 `true`。

普通绑定用 `MmdMotion.Bind(model,vmdBytes)`。对 PMX，会先把 VMD 的 CP932 骨名转换成 Unicode。存在歧义时拒绝自动绑定。自定义骨名映射调用 `MmdMotion.BindMapped(model,vmdBytes,aliases)`，`aliases` 为 `Map<string,string>`。键取自 `Vmd.Read(vmdBytes).tracks.Get(i).name`，保留转义及大小写，值为模型的显示骨名或原始骨名。只需为名称不同的轨道设置映射。未知键、缺失或歧义目标、两条轨道占用同一骨都会返回 `ok=false` 和具体错误。绑定后再修改映射不会改变已有绑定。

`binding.Sample(model.asset,pose,seconds,weight)` 复用引擎的 `SkinPose`。引擎处理坐标转换，将位移加到父级局部绑定位置，并通过同一次提交更新世界矩阵与蒙皮矩阵。无轨道骨骼使用绑定姿态。开始或中断混合时调用一次 `pose.Hold()`，随后将 `weight` 从 0 推进至 1。失败保留上一次发布的姿态。

## 增量验证

以下命令从 BlackEngine 仓根运行，使用本机编译器和受管守护入口。样本全由 `tests/Fixtures.wang` 生成。未用第三方角色、实机动作库或大文件验证兼容性。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./packages/wang-mmd
try {
    foreach ($f in 'tests/Mmd.test.wang','tests/Vmd.test.wang') {
        Invoke-BeProcess $w @('check',$f,'--ownership') 60
        Invoke-BeProcess $w @('test',$f,'--strict','-j','1') 60
        Invoke-BeProcess $w @('test',$f,'--strict','-j','1','--native') 75
    }
} finally { Pop-Location }
Invoke-BeProcess $w @('check','tests/MmdMotion.test.wang','--ownership') 60
Invoke-BeProcess $w @('test','tests/MmdMotion.test.wang','--strict','-j','1') 60
Invoke-BeProcess $w @('test','tests/MmdMotion.test.wang','--strict','-j','1','--native') 75
```

格式核对参考 [PMX 2.1](https://github.com/dskjal/OpenMMD/blob/main/docs/specification/pmx2.1-specification.md)、[PMD](https://github.com/dskjal/OpenMMD/blob/main/docs/specification/pmd-specification.md) 与 [VMD](https://github.com/dskjal/OpenMMD/blob/main/docs/specification/vmd-specification.md) 的字段说明。VMD 首行 Z 和旋转通道的第一个横坐标为零时，读取[错位副本中的控制点](https://mmdplay.uk/en/guide/vmd-interpolation-bytes)。
