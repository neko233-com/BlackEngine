# BlackEngine-template-FPS

这是一个用 Wang 编写的战术撤离射击示例。击倒四足守卫，拾取金色门卡，再前往绿色撤离区。桌面端使用 `src/Fps.wang` 的碰撞地图搭建三维空间站，移动和转向会同步改变视野。

在 BlackEngine 仓库的本包目录下执行以下命令。桌面端使用 OpenGL 2.1，需要支持多级纹理、深度纹理、至少八个片元纹理单元和两个同时写入的 RGBA16F 颜色附件。无需安装 Unity 或虚幻编辑器。

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode play
```

按键：WASD 移动/横移，Q/E 转向，Tab 切换瞄准，Shift 冲刺（K 切换），左键或空格开火，R 换弹，G 投掷手雷，F 互动，V 切换材质视图，I 切换光照视图，L 开关暖灯，Esc 退出。任务流程是先清除正前方守卫，再到情报点互动，最后抵达撤离点互动。系统语言自动覆盖简体中文、繁体中文和英文。

开局有两枚手雷。按 G 后手雷沿当前朝向飞出，碰墙停下，66 个模拟 tick 后引爆。爆炸会伤到玩家，墙可以挡住伤害。橙色舱员沿通道走向撤离点，只作动画展示，不参与战斗。

## 渲染展示

默认启用 [BlackEngine RealtimeGI](../BlackEngine-RealtimeGI/README.md)。按 **I** 依次查看同机位直接光与完整渲染的分屏、间接漫反射（放大 3 倍）、镜面反射（放大 2 倍）、仅直接光和正常游戏。按 **L** 开关左侧暖灯，可以观察桶和墙面的间接光变化。按 **G** 投雷可观察爆炸照亮整个通道。

按一次 V，在同一视角对比左侧基础色和右侧完整光照。再按一次，画面从左到右显示法线、ORM 材质通道和主光源可见度。第三次按 V 返回游戏视图。所有视图中模拟都会继续运行。

- `Lighting.wang` 使用 GGX 材质、法线和 ORM 贴图。主光源使用 2048×2048 深度阴影贴图和 3×3 PCF 过滤。枪口与爆炸产生局部光照，间接光使用 56×15×70 的世界空间网格，单元边长 0.30 米，每次更新计算两次反弹。场景加载时从静态网格和材质生成体素，运动中的舱员和守卫使用简化的遮挡体。
- 平整甲板使用半分辨率镜像视图，直接绘制人物和场景。其余不透明表面使用屏幕空间追踪，未命中时查询世界网格。第一人称枪械、手臂和 HUD 不参与反射。
- `Post.wang` 通过 BlackEngine RenderGraph 复用 RGBA16F 目标，低分辨率积分体积光、分离式泛光、色调映射和 PostFX 边缘抗锯齿依次作用于场景，最后绘制 HUD。
- `Crew.wang` 在 GPU 上使用 19 个关节播放舱员行走动画，主视图和阴影使用同一姿势。手臂跟随步枪与投掷动作。四足守卫仍使用静态绑定姿势。

玩法 API：`New()` 创建任务状态，`state.Step(input)` 推进一个模拟 tick，`Demo()` 回放完整撤离。`tests/Fps.test.wang` 覆盖命中、护甲、冲刺、碰撞、换弹、手雷引信和遮挡、情报门槛和确定性回放。

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode verify
pwsh -NoProfile -File ./run.ps1 -Mode smoke
pwsh -NoProfile -File ./measure-gi.ps1
```

`verify` 在 VM 和 native 两种后端运行 FPS、SLG、模拟经营玩法测试，并编译窗口入口。`smoke` 将 19 张 1920×1080 截图保存到 `window/build/shots/`（BMP，macOS 另存 PNG），自动比较间接光、守卫的地面倒影和暖灯恢复前后的画面。`measure-gi.ps1` 分别测量直接光和完整渲染，包含后处理，不包含 HUD、窗口呈现或截图。模式 6 为直接光，模式 0 为完整渲染。每种模式采样两组，每组预热 8 帧后统计 48 帧。GPU 查询不可用时会明确报告。`window/wang.lock` 与编辑器锁定同一个 `wang-gui` 稳定版标签和提交。

## 美术素材

示例选用了 Quaternius 两套标准版素材中的 `FBX (Unity)`、Z 轴向上的 `FBX` 和 PNG 贴图。原始文件按 [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) 授权。

- [Modular Sci-Fi MegaKit](https://quaternius.itch.io/modular-sci-fi-megakit) 提供舱壁、甲板、舱门、灯具、货箱、桶、线缆、装饰贴图和贴花。[随包许可](window/assets/Station/License_Standard.txt)
- [Sci-Fi Essentials Kit](https://quaternius.itch.io/sci-fi-essentials-kit) 提供步枪、QuadShell 四足守卫、门卡、手雷及对应贴图。[随包许可](window/assets/Equipment/License_Standard.txt)

`window/assets/Unreal` 存放来自标准包 `FBX` 目录的 Z 轴向上模型，包含天花板线槽、地面线缆、桶和手雷。BlackEngine 直接解析 FBX，光照和后处理均为本示例的 Wang 和 GLSL 实现。无需 UE 工程或插件。

- [WRAD ARMS](https://wriks.itch.io/wrad-arms) 由 wriks 制作，按 [CC0](window/assets/Crew/LICENSE.txt) 授权。第一人称手臂使用原始 FBX 和肤色贴图，着色器添加手套和袖口。
- [Cesium Man](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CesiumMan) © 2017 Cesium，按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 授权。`Crew.mesh` 重新打包了顶点、索引、骨骼权重和 48 帧关节变换。示例调整了头盔比例和服装材质，未使用原商标贴图。分发该衍生模型时请保留署名、许可链接和修改说明。

英文说明见 [README.md](README.md)。
