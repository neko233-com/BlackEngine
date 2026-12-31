# BlackEngine-Live2D

Live2D 按项目启用，默认关闭。纯 Wang 层读取模型声明、采样动作及混合表情。桌面使用 BE 的 Wang/OpenGL 渲染器，Web 使用 WebGL2。两者都可以直接加载真实 MOC3，无需安装 Live2D 编辑器或配置官方 SDK。

**运行时**　BE 使用 MIT 许可的 [Purism Core 1.1.0](https://github.com/SakuraMotion/PurismCore/releases/tag/v1.1.0) 计算模型顶点。首次显式启用会从固定的 GitHub Release 获取当前桌面平台的动态库及 Web 解释器，校验归档和每个文件的 SHA-256，并保留许可文本。文件保存在用户本地应用数据目录的 BlackEngine/live2d 中。设置 BLACKENGINE_RUNTIME_ROOT 可指定缓存根目录。缓存准备后可设置 BLACKENGINE_OFFLINE=1 离线使用。关闭的项目不触发下载。不会下载或分发官方 Cubism Core。

## BlackEngine 项目开关

从引擎源码或 Full 工具目录运行。只需要动作与表情计算时省略 `--model`。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 package status ./MyGame live2d
pwsh -NoProfile -File ./tools/be.ps1 package enable ./MyGame live2d --model assets/hero/hero.model3.json
pwsh -NoProfile -File ./tools/be.ps1 package verify ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 package disable ./MyGame live2d
```

启用命令检查项目和可选模型，写入 `vendor/BlackEngine-Live2D`、`wang.toml` 与 `wang.lock`。不会启动游戏。重复启用保留所选模型，换模型时再次指定 `--model`。停用前移除项目中的 Live2D 导入。停用保留模型原件和可共享的运行时缓存。若项目内的库文件被改动，操作会停止并保留改动。未实际引用的 Wang 模块会在打包时裁剪。

## Mac 单主播游戏

在 Apple Silicon Mac 上使用 2D 模板工程和其中的 `assets/sprites.png`。选择真实模型后，下面的游戏在左下角显示一个主播。按 V 或点击主播，在 Live2D 与原创 Spine 4.3 骨骼角色之间切换。切换不会重置战斗、分数或口型。WASD 移动，1、2、3 分别选择散射、穿透和反弹，Q 切换四种着色效果，R 重新开始，Esc 退出。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 package enable ../MyGame live2d --model assets/hero/hero.model3.json
pwsh -NoProfile -File ./tools/be.ps1 live2d arena ../MyGame
pwsh -NoProfile -File ./tools/be.ps1 live2d arena ../MyGame --start spine --voice ../talk.wav
pwsh -NoProfile -File ./tools/be.ps1 live2d arena ../MyGame --verify ../new-frames
pwsh -NoProfile -File ./tools/be.ps1 live2d arena ../MyGame --benchmark 600 --cycle 150
pwsh -NoProfile -File ./tools/be.ps1 live2d arena ../MyGame --export ../GardenPatrol
```

- `--voice` 读取本地 PCM16 WAV 的音量包络驱动两种角色，不播放音频，也不采集麦克风。省略时演示程序使用周期变化的音量。导出指定声音时包含所选文件。
- `--verify` 回放 360 个固定步，保存 4 张 1920×1080 PNG，并检查命中、反弹、粒子数量与主播切换。`--benchmark` 每帧在 Full HD 帧缓冲上绘制并等待 GPU 完成，报告渲染吞吐量。`--frames` 测试实际窗口，`--cycle` 设置两次自动切换之间的帧数。
- `--export` 生成可离线运行的游戏目录。在该目录运行 `pwsh -NoProfile -File ./Play.ps1`。这是受信任的 BE 示例入口，只读取所选工程的模型和图集，不执行工程脚本。
- 代码入口见 `editor/src/PresenterArena.wang`。`src/game/Arcade2D.wang` 的 Arena 持有一个 Presenter，使用 `host.Toggle()`、`host.Select(true)`、`host.Voice(rms)` 和 `host.Mouth(open, smile)` 控制角色。Spine 角色通过 `src/game/SpinePresenter.wang` 采样内置的原创骨骼和动画，外形由着色器绘制。此命令未提供自定义 Spine 美术导入。
- 游戏物理使用整数坐标和 60 Hz 固定步。弹道采用线段与圆形目标的扫掠检测，最多复用 160 个子弹槽和 512 个粒子槽。四种场景着色分别为森林、波纹、霓虹网格、火光。

## 2D 和 3D 场景中的多个 GameObject

在引擎根目录运行。一次选择一个或多个模型，路径均相对于游戏目录。一个模型可以实例化多次。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 live2d scene ./MyGame assets/hero/hero.model3.json assets/guide/guide.model3.json
```

命令启用可选库，保存 `live2d.scene.json`，并在 `src/be/live2d/` 准备 Scene、GameObject 和 Component 的 Wang 源文件。重复运行会检查本地改动。项目不需要 Live2D 编辑器。在 `src/gameplay.wang` 导入场景模块并在现有 Session 添加一个字段。

```wang
import "be/live2d/Scene.wang" as liveScene;

pub class Session {
    avatar: liveScene.Scene;
    // 保留游戏原有字段
}
```

在 start 中构造场景，把 `actors` 传给 `new Session { avatar: actors, ... }`。句柄由场景分配，0 代表根节点或创建失败。把句柄保存在游戏状态里，删除其他对象后重新用 Index 查行。

```wang
const actors = liveScene.New();
const hero = actors.Spawn("hero", "assets/hero/hero.model3.json", 0, false);
const guide = actors.Spawn("guide", "assets/guide/guide.model3.json", 0, false);
Assert(hero > 0 && guide > 0);
actors.objects.Get(hero).Position(0.32, 0.5, 0.0);
actors.objects.Get(guide).Position(0.68, 0.5, 0.0);
const first = actors.nodes.Get(actors.Index(hero));
const second = actors.nodes.Get(actors.Index(guide));
first.Order(2, -1);
second.Order(4, -1);
first.actor.Play("Idle", 0);
second.actor.Set("ParamAngleX", 20.0);
second.actor.PhysicsEnabled(false);
```

- 2D 使用归一化屏幕坐标，左上为原点。`Order(layer,beforeSprite)` 的第二个值是已经画完的精灵数量，-1 表示等所有精灵画完。相同位置按 layer 从小到大绘制，同层按创建次序绘制。背景画完后可调用 `first.Order(2,(session.batch.Len()/8) as int64)`，让角色位于背景与后续精灵之间。
- 在 3D 项目中把 Spawn 的末项设为 true，例如 `actors.Spawn("hero",path,0,true)`。用 `Position(-1.2,1.1,0.0)`、`Scale(3.6,3.6,3.6)` 和 `Rotation(pitch,yaw,roll)` 放置角色，单位为世界单位和弧度。模型在本地 XY 平面展开，默认高度为 1。角色读取不透明网格深度，透明角色按中心深度从远到近排序，中心深度相同时用 layer。相交透明平面不做逐像素排序。
- 将父对象句柄传入 Spawn 的第三项。子对象继承父级的局部变换与启用状态。`actors.objects.Get(hero).Enable(false)` 隐藏整个分支，`actors.Destroy(hero)` 删除该分支，`actors.Alive(hero)` 检查句柄。每个节点独立保存动作、表情、物理和参数，同一资源的实例共用纹理。
- 每个场景最多 16 个模型声明、32 个实例、256 张纹理和 512 MiB 资源快照。单帧最多 32768 个浮点值、255 个遮罩组和 1048576 个展开顶点。移动端遮罩使用模板缓冲和 0.5 透明度阈值，保留普通、加色和乘色混合。避免把一个未选择的路径传给 Spawn。
- 物理按固定 60 Hz 推进。高负载时 Android 在相邻状态间插值，iOS 使用后台游戏采样和前台 Metal 提交。插值不向游戏逻辑回写状态。启用粒子或演出同步时保留同步路径。

## 左下角 VTuber 主播

在上面的场景中调用 Presenter 创建 UI 主播。下面的三个数字分别为左边距占屏宽的比例、下边距占屏高的比例和模型高度占屏高的比例。画面旋转或改变窗口尺寸时会重新计算位置。主播不跟随世界相机，默认排在其他精灵和角色之后。

```wang
const id = actors.Presenter("主播", "assets/hero/hero.model3.json", 0.02, 0.01, 0.48);
Assert(id > 0);
const host = actors.nodes.Get(actors.Index(id));
host.Mouth(0.6, 0.3);
host.BindExpression("Smile", 0.8);
```

- 直接控制时用 `Mouth(张口幅度, 嘴角形状)`，范围分别为 0 到 1 和 -1 到 1。调用它会退出音量驱动模式。通过 `host.actor.Expression(name,weight)` 手动设置表情，或用 `host.actor.Set(id,value)` 控制自定义参数。
- 自动模式下，每个更新窗口传入 `host.Voice(rms)`，接受 0 到 1 的归一化均方根音量。也可以用 `host.PCM16(block,offset,length,channels)` 直接传入小端有符号 PCM16 字节，支持单声道和双声道，每块最多 65536 字节。音频播放或采集由游戏负责，接口不打开麦克风。
- 默认使用模型的 LipSync 参数组，未定义时使用 ParamMouthOpenY。存在 ParamMouthForm 时嘴角也会随音量变化。使用 `BindMouth(openId,formId)` 指定其他参数，`BindExpression(name,gain)` 把音量映射到模型已有的表情权重。传入空表情名取消绑定。声音停止后有短暂保持和自然闭嘴过程。不同主播独立采样。
- 在引擎源码中执行 `pwsh -NoProfile -File ./tools/test-live2d-native.ps1 -Mobile both -Scene 2d -FetchSample -CheckDisabled` 可复测开关、两份模型声明、角色层级、主播口型和表情。替换为 `-Scene 3d` 验证 3D 工程。加上 `-Installed PATH` 使用解压的 macOS 发行版构建。

## 从 macOS arm64 发布包构建

解压发行包，进入含有 `tools` 的目录。需要 PowerShell 7.7+。已包含 Wang 编译器和移动运行库，无需下载引擎源码或构建 Rust 工程。首次准备平台工具和首次启用 Live2D 可能需要网络。Android 工具安装前须阅读并接受 Android SDK 条款。iOS 需要 Xcode，工具会准备校验过的 XcodeGen。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 platform list
pwsh -NoProfile -File ./tools/be.ps1 platform install android --accept-licenses
pwsh -NoProfile -File ./tools/be.ps1 platform install ios
pwsh -NoProfile -File ./tools/be.ps1 player android ../MyGame ../output-android
pwsh -NoProfile -File ./tools/be.ps1 player ios ../MyGame ../output-ios
```

输出目录须为新目录。Android 默认生成开发签名 APK，`player aab` 可生成应用包。iOS ZIP 内含 Xcode 工程、设备与模拟器运行库。签名归档时在解压目录执行 `pwsh -NoProfile -File ./archive.ps1 -Team YOURTEAMID`。不要将签名密钥提交到游戏仓库。

## 兼容单角色项目

先用上面的 enable 命令选择模型。0.4.8 项目再次执行 enable 即可升级未修改的库。以下片段分别放入游戏的 `src/gameplay.wang` 对应位置，保留现有游戏字段与逻辑。

```wang
import live2d;

pub class Session {
    avatar: live2d.Controller;
    // 保留原有字段和方法
}

pub fn start(speed: int64) -> Session {
    const a = live2d.Actor();
    Assert(a.Load("assets/hero/hero.model3.json"));
    Assert(a.Place(0.75, 0.5, 0.85));
    a.PhysicsEnabled(true);
    return new Session { avatar: a }; // 同时初始化原有字段
}
```

游戏更新函数可直接控制 `session.avatar`。例如按下按键时调用 `session.avatar.Set("ParamAngleX", 20.0)`，松开时调用 `session.avatar.ClearOverrides()`。在开始动作时调用一次 `Play("Idle", 0)`，再用 `Stop()` 停止。通过 `Expression("Smile", 0.75)` 混合表情，传空名称清除。具体名称以模型为准。先用 `be asset live2d PROJECT assets/hero/hero.model3.json` 检查可用动作和表情。

| 方法 | 行为 |
|---|---|
| `Load(path)`、`Unload()` | 加载打包时选择的单个模型，或停止并清空当前动作、表情和参数覆盖。GPU 资源在宿主关闭时释放。|
| `Show(bool)`、`Opacity(0.0..1.0)` | 隐藏时暂停，透明度为零时继续推进。|
| `Place(x,y,scale)`、`Rotate(radians)` | 原点在左上角，中心为 (0.5,0.5)，缩放 1 表示等比适配，正角度逆时针旋转。|
| `Get(id)`、`Set(id,value)` | 读取上次求值的参数，或在动作和表情之后覆盖参数。加载前提交的模型及动作名称在首帧校验。|
| `PhysicsEnabled(bool)` | 有 physics3 时默认模拟。切换开关会重置摆链。|

工具自动生成 `project_live2d` 桥接函数。游戏每帧更新后，宿主按游戏步数采样，复用参数数组。物理每步 1/60 秒，支持多段摆链、归一化、重力、风、反射、权重和 X、Y、Angle 输入输出。这是 BE 的求解器，数值可能与 Cubism 不同。未选择模型或未声明 `avatar` 的项目不会自动创建绘制层。

Android 使用 Vulkan，iOS 使用 Metal。两端在游戏渲染通道内绘制，运行时无需网络或 Cubism Core。单张纹理至多 4096 × 4096，纹理总计最多 33554432 像素，模型需支持常规混合与遮罩。

```powershell
pwsh -NoProfile -File ./tools/player.ps1 android -Project ./MyGame
pwsh -NoProfile -File ./tools/player.ps1 ios -Project ./MyGame
pwsh -NoProfile -File ./tools/test-live2d-native.ps1 -FetchSample -Mobile both -CheckDisabled
```

最后一条命令用固定版本的 CC0 Arch-chan 模型创建独立的 demo2d 工程并检查两种打包结果。也可选择 `-Mobile android` 或 `-Mobile ios`。在模拟器或设备上运行启用版游戏，角色会自动转头，移动输入会把角色移到左侧并缩小。

## 桌面原生绘制

```powershell
pwsh -NoProfile -File ./tools/be.ps1 package enable ./MyGame live2d --model assets/hero/hero.model3.json
pwsh -NoProfile -File ./tools/be.ps1 live2d preview ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 live2d render ./MyGame ./pose.png --size 1920x1080 --param ParamAngleX=20
pwsh -NoProfile -File ./tools/be.ps1 live2d export ./MyGame ./DesktopActor
pwsh -NoProfile -File ./DesktopActor/Play.ps1
```

原生窗口使用当前桌面的 OpenGL 兼容上下文。预览默认跟随鼠标调整模型中存在的 ParamAngleX 和 ParamAngleY，Esc 退出。可用 `--frames 90` 控制退出时机。渲染命令生成透明 PNG，输出文件或导出目录须为新路径。独立导出包含当前主机的原生程序、所选模型、动态库和许可，运行不需要 BE、浏览器或网络。请另行保留素材所要求的署名与许可。

`--motion Idle --index 0 --sample 500` 指定组名、组内序号和起始毫秒。`--expression Smile --weight 0.75` 混合表情。`--param ID=VALUE` 可重复传入，最后应用。组名、表情名和参数 ID 应以实际模型为准。渲染和预览的 JSON 报告列出参数、三角形数、遮罩及提交次数。

原生 Wang 宿主可用 `be live2d runtime PROJECT` 取得经校验的动态库路径。项目的 `vendor/BlackEngine-Live2D/native/Native.wang` 提供 `Open(library,mocBytes,textureCount)`、`Actor.Apply(state)` 和 `Actor.Close()`。在当前独立的 OpenGL 上下文里调用同目录 `Live2DGL.wang` 的 `New()`，按模型纹理顺序调用 `AddTexture(width,height,rgba)`，逐帧调用 `Draw(actor,width,height,offscreen,opacity)`，离屏绘制后可用 `Pixels()` 读回。关闭上下文前先调用渲染器的 `Close()`。见 [桌面宿主](../../editor/src/Live2DHost.wang)。

当前桌面渲染器是可独立使用的原生绘制接口和播放器。桌面游戏的主渲染管线不自动叠加模型。支持常规透明、兼容加色、乘色与正反遮罩。复杂离屏图层和高级混合模式会明确报错。桌面预览自动读取 physics3，跳转时从目标时间前至多两秒开始模拟。尚未实现自动口型跟踪或声音同步。

## Web 播放

启用后 Web 导出附带 `live2d.mjs`、`be-live2d-core.mjs` 和 `be-live2d-LICENSE.txt`。指定模型时附带所选声明与引用文件组成的 `be-live2d.bin`。再次关闭并重新导出会清除这些文件。页面提供一个独立的透明画布。首次调用时从同目录加载解释器，无需设置全局 Core。

```js
import {openLive2D} from './live2d.mjs';
const actor = await openLive2D(document.querySelector('#portrait'));
if (actor.groups.includes('Idle')) actor.play('Idle', 0);
if (actor.expressions.length) actor.expression(actor.expressions[0], 0.75);
const start = performance.now();
let frame;
function render(now) {
  actor.draw((now - start) / 1000);
  frame = requestAnimationFrame(render);
}
frame = requestAnimationFrame(render);
window.addEventListener('pagehide', () => {
  cancelAnimationFrame(frame);
  actor.dispose();
}, {once: true});
```

`draw(seconds)` 使用从当前动作起点算起的秒数。`play(null)` 和 `expression(null)` 清空选择。`set(id, value)` 在表情之后覆盖参数并限制范围，传入 `null` 解除覆盖。可以用 `source` 传入打包数据的 ArrayBuffer 或 URL。支持基础绘制顺序、透明度、普通/加色/乘色混合以及正反遮罩。未实现物理模拟、自动口型、声音同步和新版离屏层合成。模型不兼容或缺少 Core 会明确报错。

## 在项目中使用

以下声明适用于与 `BlackEngine-Live2D` 同级的 Wang 工程。根据项目的 `wang.toml` 所在位置调整路径。

```toml
[dependencies]
live2d = { path = "../BlackEngine-Live2D" }
```

```wang
import live2d;
@Version("1")

@Test
fn FlagAtHalfSecond() {
    const p=live2d.New();
    const files:List<string> = List.New();
    files.Push("kite.moc3");
    files.Push("cloth.png");
    files.Push("wind.motion3.json");
    const manifest=r#"{"Version":3,"FileReferences":{"Moc":"kite.moc3","Textures":["cloth.png"],"Motions":{"Wind":[{"File":"wind.motion3.json"}]}}}"#;
    Assert(p.LoadModel(manifest,files));
    const wind=r#"{"Version":3,"Meta":{"Duration":1,"Fps":30,"Loop":true,"CurveCount":1,"TotalSegmentCount":1,"TotalPointCount":2},"Curves":[{"Target":"Parameter","Id":"Flag","Segments":[0,0,0,1,8]}]}"#;
    Assert(p.LoadMotion(wind));
    Assert(p.LoadExpression(r#"{"Type":"Live2D Expression","Parameters":[{"Id":"Flag","Value":2}]}"#));
    const pose=live2d.Parameters();
    Assert(pose.Sample(p.motion,0.5));
    Assert(pose.Apply(p.expression,0.5));
    AssertEq(pose.Get("Flag"),5.0);
}
```

`New()` 返回持有模型、动作与表情的 `Player`。三个 `Load` 方法各自验证候选，失败返回 `false` 并设置 `error`，保留旧内容。成功换模型会清空旧动作与表情。它们是独立操作。要整组切换，请在另一个 `Player` 中完成全部校验，成功后再交给游戏。直接使用各 `Read` 方法时，先检查 `ok`，失败只读取 `error`。加载成功的数据请按只读使用。

## 支持范围

| 入口 | 数据与限制 |
|---|---|
| `ReadModel(raw:string) -> Model` | 要求版本 3、`FileReferences.Moc` 与 `Textures` 数组。保留纹理顺序、命名表情、动作组和声音。空组名及名称中的点、方括号都按字面处理。返回的 `files` 按首次出现去重，包括声明的 Physics、Pose、UserData、DisplayInfo、MotionSync 文件。后五种只登记路径。|
| `Check(model,files) -> string` | 传入相对模型目录的实际文件清单，成功返回空字符串。逐项核对大小写并拒绝重复或冲突项。只接受正斜线分隔的相对路径，拒绝目录回退、驱动器名、URI、反斜线、控制符、百分号和常见设备名。宿主须先核验真实目录、链接和普通文件。|
| `ReadExpression(raw:string) -> Expression` | `Type` 为 `Live2D Expression`，省略 Version 视为 3。支持 Add（默认）、Multiply、Overwrite。同一表情中 ID 必须唯一。可读 `fadeIn` 和 `fadeOut` 秒数，未设置为 -1。|
| `ReadMotion(raw:string) -> Motion` | 版本 3，必须有正时长、帧率、曲线数、段数和点数。核对实际计数并拒绝空曲线、重复目标、时间倒退、残段和未知段号。支持线性、三次贝塞尔、阶梯、反向阶梯。贝塞尔时间控制点须不递减，受限模式检查分段的三等分时间（允许 1 毫秒舍入误差），自由模式二分求时间。|
| `Parameters() -> State` | `Set(id,value)` 写参数基值，`Get(id)` 取 Parameter，`PartValue(id)` 取 PartOpacity，`ModelValue(id)` 取模型 EyeBlink、LipSync 和 Opacity。未赋值的通道返回 0。模型组 ID 从 `model.eyeBlink`、`model.lipSync` 读取。口型组另接受 MouthOpen 作为别名。|

每帧由调用者准备基础参数，传入 `Sample(motion,seconds)` 的是绝对播放秒数（0 至 10⁹）。单次播放停在末值，`Meta.Loop` 缺省为假，启用后在整周期处回到起点。曲线段使用左闭右开区间，最后一点取末值。采样只覆盖当前动作的目标，不清空无关通道。可帧间复用同一状态，按时间二分查找预解析的曲线段。

`Apply(expression,weight)` 将当前参数与完整运算结果按 0 到 1 权重线性混合，提交前检查全部结果。不要在上一帧叠加后的值上重复叠加同一表情。非动作控制的通道须由调用方每帧恢复基值。权重、淡入淡出、眨眼与口型组映射都交给宿主处理。事件内容不执行，其他布局和显示元数据不参与采样。

每个 JSON 最多 4 MiB、32 层、262144 个词法单元，字符串解码后最多 4096 字节。模型上限为 256 个纹理槽、1024 个表情、4096 个动作引用、4096 个去重文件。文件清单最多 65536 项。每个表情或动作最多 4096 个通道，参数绝对值上限 1000000。动作时长为 0.000001 至 86400 秒，帧率大于 0 且不超过 1000。超限输入或不支持的路径与曲线返回错误。

## 只读检查项目

引擎仓库中的 [Agent 入口](../../tools/live2d-asset.ps1) 从目标项目启动[原生检查器](../../src/tools/Live2DInspect.wang)。项目必须有 `blackengine.project/1` 格式的 `blackengine.project.json`。在引擎根目录执行，示例中的工程和模型路径需换成已有文件。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset live2d ./MyProject assets/hero/hero.model3.json --sample 500
```

省略 `--sample` 时从 0 毫秒取样，支持 0 至 86400000 的整数。模型文件位于 `assets/` 下，引用以模型目录为根，路径大小写须匹配，目录和文件均拒绝链接。第一遍只解析工程标记与模型声明，宿主逐一核对路径，第二遍核对模型 SHA-256 后检查资源。返回前再次检查长度及修改时间。命令不创建 GUID、`.meta` 或导入缓存到工程内。请在本地稳定副本上运行，两次检查之间没有文件系统事务保证。

成功时输出一行 `be.live2d-inspect/1` JSON。查看 `files` 获取去重后的相对路径，`motions` 按声明顺序报告分组、文件、声音及各通道值。每个 `expressions` 项独立报告运算、操作数与从零初值按权重 1 得到的示例值，未叠加到动作上。`eyeBlink`、`lipSync` 列出组内参数。报告固定为 `core:false`。

- `textures` 来自实际 PNG 解码。只接受 RGB8 或 RGBA8 非交错图，每张不超过 16 MiB，长宽各不超过 4096，总像素数不超过 33554432。
- `audio` 对 PCM16 WAV 报告声道、采样率和帧数。MP3 与 OGG 仅核对签名，单文件上限 32 MiB。辅助 JSON 只检查对象结构。
- `.moc3` 仅检查普通非空文件及尺寸，最多 128 MiB。引用文件总量上限 256 MiB，动作与表情样本的累计编码上限 4 MiB。缺失、陈旧或非法输入都会报错。

## 验证

用 `pwsh -NoProfile -File ./tools/test-live2d-package.ps1 -Web` 验证开关、归档裁剪、修改保护和重复导出。用 `pwsh -NoProfile -File ./tools/test-live2d-native.ps1 -FetchSample` 验证 [CC0 模型](https://github.com/Speykious/arch-chan) 的三种姿态、原生窗口和独立导出。也可用 `-SampleRoot PATH` 指向同版本 Live2D 文件夹。测试素材不会进入引擎发行包。

在 BlackEngine 根目录使用本机已准备的 Wang 编译器。只运行受影响的文件。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
$pkg = 'packages/BlackEngine-Live2D'
Invoke-BeProcess $wang @('check',"$pkg/src/Live2D.wang",'--ownership') 45 -SlotWaitSeconds 15
foreach ($suite in 'Model','Playback') {
    $entry = "$pkg/tests/$suite.test.wang"
    Invoke-BeProcess $wang @('check',$entry,'--ownership') 45 -SlotWaitSeconds 15
    Invoke-BeProcess $wang @('test',$entry,'--strict','-j','1') 45 -SlotWaitSeconds 15
    Invoke-BeProcess $wang @('test',$entry,'--strict','--native','-j','1') 60 -SlotWaitSeconds 15
}
```

macOS arm64 实测入口与两组测试通过所有权检查。[模型清单](tests/Model.test.wang) 3 项和[参数回放](tests/Playback.test.wang) 6 项在 VM 和 native 各通过 9 项。包含跨目录拒绝、同名冲突、循环边界、非线性时间、控制点约束、无效替换与越界运算不部分写入。未测第三方模型、官方运行时对照、窗口或其他平台。

检查器的定向验证也在仓库根目录执行。

```powershell
. ./scripts/guard.ps1
$wang = Get-Wang
$entry = 'tests/Live2DInspect.test.wang'
Invoke-BeProcess $wang @('check',$entry,'--ownership') 60
Invoke-BeProcess $wang @('test',$entry,'--strict','-j','1') 85
Invoke-BeProcess $wang @('test',$entry,'--strict','--native','-j','1') 85
pwsh -NoProfile -File ./tools/test-live2d-asset.ps1
```

macOS arm64 的检查器与测试通过所有权检查，VM 与 native 各通过 2 项。临时项目使用原创 1×1 PNG、2 帧 WAV 和占位文件，含中文与空格路径。实际 `be asset live2d` 读取 5 个去重文件，在默认时间与 500 毫秒分别得到 0 和 4，独立表情值为 2。11 个反例包括错误时间、越界引用、大小写不符、缺失、两类链接、四类损坏文件和过期的清单摘要。项目文件名与哈希前后一致。压缩音频、Windows 与 Linux 未实测。

## 格式依据

字段和段号参见 Live2D 发布的 [model3.json](https://github.com/Live2D/CubismSpecs/blob/master/FileFormats/model3.json.md)、[exp3.json](https://github.com/Live2D/CubismSpecs/blob/master/FileFormats/exp3.json.md) 和 [motion3.json](https://github.com/Live2D/CubismSpecs/blob/master/FileFormats/motion3.json.md)。计算语义参考 [Expression Motion](https://docs.live2d.com/en/cubism-sdk-manual/expression/) 与 [Motion](https://docs.live2d.com/en/cubism-sdk-manual/motion/)。官方工程的资源组织示例见[添加模型](https://docs.live2d.com/en/cubism-sdk-tutorials/model-add-to-sample-project/)。

## 当前 Wang1.0.11 纯离线模型验收 / Current offline source scope

根包以 `src/Live2D.wang` 为入口，依赖内嵌 JsonWire，不需要外部 git/path 依赖。当前只验 Cubism3 JSON sidecar 文档/路径清单/参数与表情采样模型；未打开任何真实模型、纹理、音频、外部资源或原生运行时。历史原生/窗口/样例记录以上述原工具链为限，`src/Native.wang`、linked LipSync、视觉模型、宿主/渲染/外部资产图均未迁移或运行。

官方 Wang1.0.11 CWANG=0，BlackEngine >=0.5.0，Mac ARM64 stock：strict核心150函数/4模块，文档85/3，诊断为零；原 Model3 + Playback6 用例各通过 Source/WBC/native（27次实际执行、无失败/跳过/不支持）。四次官方语义导入重命名58个准确区间：内嵌 JsonWire、ModelDocument、两文件 Live2DModel，均正式 preview/apply 通过；原业务逻辑、断言、保护字面量/注释、清单和其它未迁移源文件保持不变。实际凭证 `273d19974952f5e19fa53613e33789b3e1cee82867cec8b47cee397b9523e5ad`。独立 Linux x64 命名 `GameLive2D` branch-installed 严格151函数/5模块及合成离线模型 Source marker 实际通过（[run52866370680](https://github.com/neko233-com/BlackEngine/actions/runs/52866370680)，v3 lock `7fdff98c6b62208d2ec872fb099a2ddc5104d3104547873075238629b04fc17d`）；同一准确源码 [live2d-offline-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/live2d-offline-v0.1.0) 独立冻结，非另一次 tag 安装运行；无真实动画渲染、设备/窗口、Live2D 原生运行时、外部资产或 Full 验收。

Current offline source only, exact original3+6 cases and independent document/core strict checks. No renderer or native/linked LipSync/asset claim. From the package root:

```bash
wang check . --ownership --json
wang check src/Document.wang --ownership --json
wang test tests/Model.test.wang --strict -j1 --result-json
wang test tests/Playback.test.wang --strict -j1 --result-json
# For each explicit file use --wbc --result-json or --native as selected.
```

Independent Linux x64 named branch consumer passed strict151/5 and synthetic inline model/motion Source marker at exact immutable source `2355f305028df8276e16d187396b82c44bf043f0`; [source-only tag](https://github.com/neko233-com/BlackEngine/releases/tag/live2d-offline-v0.1.0) freezes those same bytes without claiming a separate tagged runtime repetition. No native host, linked LipSync, texture/MOC/asset access, physical or rendering claim.
