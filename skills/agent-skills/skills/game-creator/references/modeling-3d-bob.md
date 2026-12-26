# Bob 3D 建模与 GLB 资产（替代 Blender 默认建模路径）

适用：游戏武器、道具、盾牌、盔甲件、建筑、城墙塔楼、攻城器械、机关与带骨骼动画的角色/坐骑模型。**默认用 [Bob](https://github.com/Bndrwe/bob)（MIT License）写参数化脚本建模并导出 GLB，不把 Blender 手工建模作为默认路径。** Blender 只在用户明确要求人工雕刻、手绘贴图或精修时作为下游打开 GLB 的工具；美术原画与立绘仍按 [美术指导](art-direction.md) 出 2D 设定图作为 Bob 比例锚点。

本文命令与坑位均在 **Bob 1.1.1 + Godot 4.7.2** 上实机验证（Linux x86-64 原生运行 Bob，Windows PC 跑 Godot 导入验收）。维护时按新版本重测并更新版本标记。

## 为什么选 Bob

- **为 AI agent 设计**：一个约 1.16 MB 的静态单文件，无第三方动态库依赖；官方基准平均比 Blender 快约 192 倍。语言说明内建 `bob spec`（约 1,000 token），按需查子主题。
- **自带机器可读建模自检**：`bob eval --json` 每个零件返回闭合实体（`watertight`）、面数、体积、包围盒 `bbox_min/bbox_max`、材质名、分件数 `components` 和 `warnings`（两件未接触、仅点线接触、部件间隙 almost touch、布尔丢材质等），agent 不看图也能先修对几何。
- **直出游戏 GLB**：PBR 材质（金属度/粗糙度/玻璃/次表面散射/颜色）、`names="humanoid"` 兼容 Godot/Unity/VRM 的骨骼名、骨骼蒙皮 `bind` 与多段**命名动画 clip** 导出 GLB，还返回每段 clip 的时长与根位移速度 `log` 供滑步核对。

## 运行环境与安装（按平台选路，严禁擅自改系统或重启）

Bob 官方二进制是 **Linux x86-64 ELF**（编译器 Rattle 只产 x86-64 Linux 程序），1.1.1 在 Debian 6.6 内核 Linux x86-64 实测直接原生运行，无需 Docker。

| 环境 | 推荐运行方式 | 注意与禁区 |
|---|---|---|
| **Linux x86-64 原生 / 云主机 / Linux 容器（首选）** | 下载 `bob-linux-x86_64` 到项目内 `.tools/bob/bob`，校验 SHA256 后 `chmod +x` 直接执行；或跑 `python scripts/bob_model.py install --dir .tools/bob` | 官方安装器 `tools/install.sh` 也可。临时验证文件放项目内，不放 `/tmp` 系统根临时目录。 |
| **Windows 原生 PC（WSL2 可用）** | 官方 `tools/install.ps1`：在 WSL 内装 `~/.local/bin/bob`，在 `%USERPROFILE%\.local\bin` 生成自动转换路径的 `bob.cmd` | 也可显式给 `bob_model.py` 传 `--via-wsl` 调用。 |
| **Windows 原生 PC（WSL2 服务未启用）** | 改用**用户已有的 Linux 云主机 / Docker Linux 容器**跑 Bob，把项目子目录挂进去读写 `.pipe` 与 `.glb` | 实测 `HCS_E_SERVICE_NOT_AVAILABLE` 代表 Hyper-V/WSL2 宿主服务没开。**禁止**擅自执行 `wsl --install`、改 Windows 可选功能或重启用户机器；如实说明并走远程 Linux/容器路径。 |
| **macOS** | 官方安装器走 Docker（Apple Silicon 默认 QEMU 跑 amd64） | 官方说明 Rosetta 结果不可靠；`BOB_NATIVE=1` 的 Metal 源码构建标为实验性，不默认依赖。 |

所有安装器与二进制来源：`https://github.com/Bndrwe/bob`（Release 的 `bob-linux-x86_64` 或仓库 `dist/bob-linux-x86_64` 与 `SHA256SUMS`）。`bob_model.py install` 只在原生 Linux x86-64 上下载并强校验 SHA256，不静默跑远端 PowerShell 脚本。

## 标准工作目录与命令

每个模型资产放在游戏项目目录（不放进 Skill 仓库）：

```
assets/models3d/<asset_id>/
  asset.pipe       # Bob 参数化建模源脚本（进版本控制，方便迭代改尺寸/换材质/批量变体）
  asset.glb        # 交付给引擎的模型（Godot/Unity/Web three.js 直接导入）
  preview.png      # 静态件预览图（供视觉验收）
  asset.report.json# bob_model.py 落盘的自检报告（watertight、bbox、warnings、GLB 内 clips）
```

封装脚本：[bob_model.py](../scripts/bob_model.py)（纯 Python 标准库、可独立拷贝到任何项目运行）。`--scene` 不传时脚本自动判断：源码含 `bind(` 或 `skeleton(` 走角色骨骼导出（不加 `--scene`），否则走静态多零件 `--scene` 导出。

```sh
# 1. 体检：Bob 是否可执行、版本号
python skills/game-creator/scripts/bob_model.py doctor

# 2. 建模 + JSON 实体自检 + 导出 GLB + 静态预览图（默认要求 watertight、零 warnings）
python skills/game-creator/scripts/bob_model.py build assets/models3d/halberd/asset.pipe \
  --out assets/models3d/halberd/asset.glb --preview assets/models3d/halberd/preview.png

# 3. 单独检查任意 GLB 的网格/材质/skin/动画片段清单（纯 Python 解析 GLB JSON chunk）
python skills/game-creator/scripts/bob_model.py inspect-glb assets/models3d/knight/asset.glb
```

退出码：`0` 通过；`1` 建模自检或输出 GLB 检查未通过（报告 JSON 已落盘供修脚本）；`2` 参数或输入文件错误（含对带 `clips(` 脚本误用 `--preview` 的拦截）；`3` Bob 不存在、运行失败或超时。

## Bob-Pipe 语法速查与实测坑（每条都来自真实报错）

先跑 `bob spec` 拿官方最新语法，按需 `bob spec materials|scene|anim|rig|sculta|cli`。坐标约定：**Z 向上、单位米、角度为度**，角色身体朝 `-y`、左手在 `+x`。

| 主题 | 规则与踩坑实录 |
|---|---|
| 函数与变量 | 自定义函数写 `def both(m) = m | mirror(x)`；**不支持 `lambda m:`**（实测报 `unexpected 'm'`）。列表推导 `[e for i in range(n)]`、`spline(pts,n)` 可用。 |
| 落地与居中 | 形状默认以原点为中心：`cyl(1,2)` 跨 `z=-1..1`；要底面在 `z=h` 写 `z0=h`（如 `cyl(0.02,2.0,z0=0)`）。 |
| 挤出方向 | `extrude2d([(x,y),...], h)` 轮廓在 **XY 平面、沿 Z 轴挤出** `0..h`。做竖直侧刃/牌面先在 XY 画 `(x,z)` 轮廓，再 `rot(90,0,0)` 并把厚度居中 `move(0, t*0.5, 0)`——不旋转会把刀刃平铺在地面。 |
| 布尔闭合 | 子件与主体必须**体积重叠**；只在棱线或角点接触不闭合。切割刀具必须完全穿透，否则会留下一层薄皮。倒角 `bevel(vertical|all, w, segs=2)` 提升高光棱线。 |
| 材质保留 | `add()` 布尔并集**只保留左侧材质**（警告 `mat "steel" lost, the union keeps "wood"`）。**不同颜色/材质部件不要 `add` 成一个零件**，保持独立命名零件各自 `.mat(...)`，再统一导出。 |
| 中间件隐藏 | **所有不希望导出的辅助网格变量一律用 `_` 前缀**（如 `_blade`、`_half`）。不带 `_` 的中间变量也会成为 GLB 里的独立 mesh！ |
| 多零件导出 | 静态多零件 `--out x.glb` **默认只写最后一个零件**（其余仅提示）。刚性多材质装配必须加 **`--scene`**，或先用 `group("hilt/guard", [...], pivot=(...))` 组织节点再 `--scene`。 |
| 多部件间隙 | 未做布尔的分离多材质零件（如胸甲与双腿）不会触发 `pieces` 警告，要用 `bbox_min/bbox_max` 核对衔接高度并加骨盆/关节桥接件，避免穿帮断腰。`mirror(x)` 产生的左右双腿是正常 `components=2`，不算错误。 |
| 减面与 LOD | `join(a, b)` 不做布尔直接拼网格（快，适合树枝/尖刺），`decimate(ratio)` 减面且保留蒙皮权重；可按 `body_LOD0 = ...`、`body_LOD1 = _b | decimate(0.3) | bind(p)` 命名供引擎自动 LOD。 |
| 轻量预览 | 静态件：`bob eval -q --preview --render preview.png asset.pipe`（400px、8spp，几秒出图），终稿去 `--preview` 并用 `--size` 或脚本内 `render(size=(w,h), spp=64)`。**切勿对带 `clips(` 的角色脚本跑 `--preview`**：实测会把所有片段所有帧全渲成 `preview_0000.png ... _0182.png`（一次 183 张 PNG）！角色静态预览另存一份删掉 `clips(...)` 行并给 `clip` 赋值的脚本再渲染，或直接进引擎验动画。 |

## 骨骼角色与多段动画（实测规则）

- 骨骼用 `skeleton("biped", 1.72, names="humanoid", root=true, hips=..., ..., add=[("weapon_r", head, tail, "hand_r", "socket")])`：`names="humanoid"` 对应 Godot/Unity/VRM 骨名，也可选 `"mixamo"`、`"unreal"`；`root=true` 加地面根骨；`add` 的 `"socket"` 骨留给**引擎内换装挂点**。
- **`clips(...)` 参数规则**：内建动作名位置传参（`"idle"`, `"walk"`, `"run"`, `"jump"`, `"turn"`, `"wave"`, `"attack"`）；**自定义动作名必须写关键字秒数**：`clips("attack", idle_loop=4.0, walk_loop=1.1, surrender=1.5)`。直接位置传 `"surrender"` 会报错 `clips: takes the names of all clips ... not 'surrender'`。
- **`cycle()` 只认内建动作名**：`cycle(rig, clip)` 传 `"idle_loop"` 会报 `cycle: takes a skeleton and "walk"...`。自定义名先映射内建基础动作再叠 `pose`：
  `base = "idle" if clip=="idle_loop" else ("walk" if clip=="walk_loop" else ("attack" if clip=="attack" else "idle"))`；非内建片段（如投降）用 `pose(rig, ...)` 加 `keys(t, [...])` 写关键帧。
- **手持武器直接 bind 到手骨**：在静止手部世界坐标处建模（如手握在 `(-0.50,0,0.90)`，剑刃沿 Z 立起），写 `blade = _blade | bind(p, "hand_r") | mat("steel", metallic=1.0, roughness=0.2)`。它会随手腕刚体运动最稳定；**不要把长剑网格 `bind` 到 socket 骨上**（socket 骨局部轴沿 bone 方向，会把长刃转成斜甩/横向）。外置换装武器则由引擎在 `weapon_r` 节点下挂载。
- 蒙皮顺序：先做完全部几何变换（`scale/move/rot/add`），**最后一步再 `bind(p, ...)`**，然后跟 `smooth(...)`、`mat(...)`；否则后续几何变换会在绑定姿态上二次扭曲。飘带/尾摆用 `jiggle(p, [...], stiffness=2.8, damping=0.2)`。

最小可用骨骼片段（完整关节坐标已实跑通过；Godot 命名约定：`_loop` 自动循环，`attack`/`surrender` 单次播放）：

```python
clips("attack", idle_loop=4.0, walk_loop=1.1, surrender=1.5)
rig = skeleton("biped", 1.72, names="humanoid", root=true,
  hips=(0,0,0.90), spine=(0,0,1.04), chest=(0,0,1.22), neck=(0,0,1.44), head=(0,0,1.52),
  shoulder_l=(0.19,0,1.38), arm_l=(0.24,0,1.34), forearm_l=(0.38,0,1.10), hand_l=(0.50,0,0.90), fingers_l=(0.56,0,0.84),
  shoulder_r=(-0.19,0,1.38), arm_r=(-0.24,0,1.34), forearm_r=(-0.38,0,1.12), hand_r=(-0.50,0,0.92), fingers_r=(-0.56,0,0.86),
  thigh_l=(0.10,0,0.86), shin_l=(0.10,0,0.46), foot_l=(0.10,0,0.07), toes_l=(0.10,0.14,0.02),
  thigh_r=(-0.10,0,0.86), shin_r=(-0.10,0,0.46), foot_r=(-0.10,0,0.07), toes_r=(-0.10,0.14,0.02),
  add=[("weapon_r",(-0.50,0,0.90),(-0.50,0,1.90),"hand_r","socket")])
base = "idle" if clip=="idle_loop" else ("walk" if clip=="walk_loop" else ("attack" if clip=="attack" else "idle"))
p0 = cycle(rig, base)
sur = 1.0 if clip=="surrender" else 0.0
p = pose(p0, arm_l=(0,0,155*sur) if sur else (0,0,0), arm_r=(0,0,-155*sur) if sur else (-45,0,0), forearm_r=-30 if not sur else 0, move=(0,0,-0.18*sur))
blade = box(0.045,0.012,0.82,at=(-0.50,0,1.40)) | bevel(vertical, 0.004) | bind(p, "hand_r") | mat("steel", color="#e6edf5", metallic=1.0, roughness=0.18)
# 其余胸甲/头盔/护腿同理各自 bind(p, 对应骨名) 与独立 mat(...)，--out knight.glb 一次导出全部绑定网格与 4 段 clip。
```

## 导出验收：从 `report` 到 Godot / Unity / Web

### 1. 先过 JSON 自检（`bob_model.py build` 自动做）

- `bob eval --json` 成功时 stdout 为单个 JSON：`{"ok":true, "elapsed_ms":..., "parts":{name:{"faces","watertight","volume","bbox_min","bbox_max","material","components"?}}, "warnings":[...], "log":[...], "written":[...]}`；失败退出码为 1 且输出 `{"ok":false,"error":"line L col C: ..."}`（错误信息同时给行列号和原因，精确改那一行）。
- **退出码 0 不等于模型合格**：未接触的部件、间隙 `almost touch`、材质丢失都会以 `warnings` 返回而退出码仍是 0。默认门禁：`ok=true`、所有零件 `watertight=true`、**`warnings` 为空**（确认无害才加 `--allow-warnings`）。同时核对 `bbox_min.z` 是否落在设计地面/挂点高度。

### 2. Godot 4 实测行为（版本证据：Godot 4.7.2 + Bob 1.1.1）

以下均在 Godot 4.7.2 headless `--import` + 实例化实测得到：

- **朝向**：Bob 脚本内 Z-up、角色面朝 `-y`，导出的 **GLB 静止面朝 `+Z`**。Godot 的 3D 默认前方是 **`-Z`**，因此实例化后需要绕 Y 转 180°（`root.rotation.y = PI`）或在外层包一个旋转节点，使模型正面与移动方向（`Basis.looking_at` 的 `-Z`）一致。
- **动画名 `_loop` 会被去掉**：Bob 导出的 GLB clip 名为 `idle_loop`、`walk_loop`、`attack`、`surrender`；Godot 导入器**识别 `_loop` 后缀、自动开启循环并把 `_loop` 从片段名中剥掉**——实测 `AnimationPlayer.get_animation_list()` 返回 **`["attack", "idle", "surrender", "walk"]`**！业务代码里写 `"idle"`、`"walk"`（不要写 `"idle_loop"`），需要不循环的受击/攻击/投降动作不要以 `_loop` 结尾。
- **骨骼与材质**：`names="humanoid"` 的 1.72m 骑士实测导入 `Skeleton3D` 共 **50 根骨**（含 root、socket、指骨等），9 个分离材质网格（钢甲 `metallic≈0.88`、皮革、布裙、金护手）在 Godot 中生成对应 `StandardMaterial3D`，导入零报错。Bob 材质基于金属度/粗糙度，无 UV 要求可直接用；若角色要用 UV 贴图，注意 Bob 默认世界空间盒投影且无 UV，需要 UV 时按其仓库 `tools/glb_uv.py` 补 UV 后重新导入验收。
- **参考速度防脚滑**：`report.json` 的 `log` 字段直接给每段 clip 的根位移速度（实测 `"clip walk_loop: 1.1 s, repeats, 0.90 m/s"`、`"clip attack: 1 s, 0.00 m/s"`），把 `walk_loop` 的 `0.90 m/s` 写进 [3D 动画](animation-3d.md) 位移来源契约核对控制器速度。

Godot headless 验收片段（放进游戏临时脚本，跑完即删）：

```gdscript
extends SceneTree
func _init() -> void:
    call_deferred("_run")
func _run() -> void:
    var ps: PackedScene = load("res://assets/models3d/knight/asset.glb")
    assert(ps != null)
    var inst: Node3D = ps.instantiate()
    get_root().add_child(inst)
    var skel := _find(inst, "Skeleton3D") as Skeleton3D
    var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
    print("bones=", skel.get_bone_count() if skel else -1, " clips=", ap.get_animation_list() if ap else [])
    assert(skel != null and skel.get_bone_count() > 10)
    assert(ap != null and ap.has_animation("idle") and ap.has_animation("walk") and ap.has_animation("attack"))
    inst.rotation.y = PI  # 模型 +Z 朝前 → 对齐 Godot -Z 前方
    quit(0)
func _find(n: Node, cls: String) -> Node:
    if n.get_class() == cls: return n
    for c in n.get_children():
        var r := _find(c, cls)
        if r != null: return r
    return null
```

### 3. 同屏规模选型（性能不妥协）

- **独立英雄、BOSS、兵种图鉴展示、精锐士兵近景、攻城器械、关卡建筑**：用 Bob 出带独立材质与骨骼的 GLB，立体感与细节优先；导入 Godot 后可在离屏 SubViewport 里拍 3/4 视角胸像供 UI 头像使用。
- **数千至上万同屏兵海**：1 万个独立 `Skeleton3D + AnimationPlayer` 节点会压垮主线程与 draw call；万人场景用合并网格 MultiMesh + 顶点着色器骨骼/部位变换（按部件 ID 驱动摆臂、劈砍、拉弦、跪降），或把 Bob 产出的静态单件网格减面后合并进 MultiMesh 源网格。普通散兵与近景主角分层搭配。

延伸阅读：[3D 动画](animation-3d.md) · [场景和技术美术](environment.md) · [美术指导](art-direction.md) · Bob 官方仓库 `https://github.com/Bndrwe/bob`（`skills/bob/SKILL.md`、`skills/bob/scenes.md`、`examples/game_character.pipe`）。
