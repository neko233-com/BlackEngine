# BlackEngine RealtimeGI

在桌面 OpenGL 兼容上下文中给不透明三维场景增加动态间接光和反射。场景在运行时生成世界空间体素，无需 UV2、离线烘焙或手工布置探针。该包在 BlackEngine 源码树中使用，与编辑器共用锁定的 wang-gui 稳定版标签和提交、DesktopGL 和 RenderGraph。已有 AutoGi 和 DynamicGi 的默认行为保持不变。

## 接入普通 Scene

在引擎根目录用 `pwsh -NoProfile -File ./tools/be.ps1 package plan PROJECT realtime_gi` 查看依赖计划。项目中的包名为 `realtime_gi`。在创建窗口且上下文可用后初始化一次。

```wang
import gui;
import realtime_gi as gi;

// v is the active Ui. sc is a core.Scene.
const lighting=gi.FromScene(v,sc);
gui.begin_mesh(v);
lighting.Attach(shader);
gui.end_mesh();
```

`FromScene` 读取可见且完全不透明的网格、原始 TRS、材质颜色、自发光色、环境光和方向光。最长边划分为 56 格，边缘留出空白，默认两次反弹。调用方先编译含以下接口的表面着色器。示例见 [FPS 材质](../blackengine-template-fps/window/src/Lighting.wang)。

1. 在顶点着色器版本声明后拼接 `gi.Vertex()`。用 `giProject(worldPosition)` 计算投影，用 `giProject(cameraPosition) - worldPosition` 计算视线。保留原世界坐标用于照明和阴影。
2. 在片元着色器版本声明后拼接 `gi.Surface()`。先调用 `giClip(worldPosition)`。输入世界空间单位法线、指向眼睛的单位向量、线性基础色、粗糙度、金属度和环境遮蔽值。将两个输出加入线性 HDR 颜色后再做曝光和色调映射。
3. 每个使用该接口的程序链接后调用一次 `Attach`。默认保留纹理单元 4 到 7，材质可以使用 0 到 3。直接光和阴影由宿主渲染器负责。

```glsl
vec3 diffuse, specular;
giLighting(p, n, v, base, rough, metal, ao, diffuse, specular);
gl_FragColor = vec4(direct + diffuse + specular, 1.0);
```

最小路径只需要一次场景绘制。将下面的调用放在 `gui.begin_mesh` 和 `gui.end_mesh` 之间。退出前在原上下文上调用 `lighting.Release()`。

```wang
lighting.world.BeginFrame();
lighting.Begin(v);
lighting.Configure(shader,v.width,v.height);
// Draw opaque geometry with the attached program.
lighting.End();
```

- 每帧的 `world.BeginFrame()` 清除上帧的临时几何和点光源。随后可调用 `world.Light(x,y,z,r,g,b,radius)`，颜色为线性强度，返回 false 表示参数无效或超过 16 盏灯。使用 `world.Box`、`world.Triangle` 或 [Indexed](../../src/render/RealtimeGiMesh.wang) 注册遮挡，最后一个参数为 true 时仅在本帧有效。材质使用 [grid.Material](../../src/render/RealtimeGi.wang) 编码线性 RGB8 与发光强度。
- 用 `lighting.Environment(sc)` 更新环境和方向光。用 `lighting.Rebuild(sc)` 重新读取原边界内的几何及材质。大幅扩展场景时释放旧实例，再次调用 `FromScene`。频繁移动的对象应从静态层排除，逐帧使用动态层。
- 自定义网格可用 `gi.Open(v,minX,minY,minZ,nx,ny,nz,cell,bounces,firstUnit)`。每轴 3 到 256 格，总计最多 524288 格。支持 1 到 4 次反弹，默认每探针 20 条射线，每条最多 18 步。可调 `rays`、`steps`、`diffuse` 和 `reflections`。

## 可选的精细反射

- 平整反射面用 `lighting.Plane(nx,ny,nz,d)` 指定，默认是 y=0。正半空间保留。在 `Begin` 和主绘制之间，调用 `BeginMirror(width,height)`、`Configure`，绘制同一批世界几何和动画，再调用 `EndMirror()`。主绘制前再次调用 `Configure`。排除界面和第一人称手臂。
- 开启 `screenSpace` 后，主绘制使用 RenderGraph 的两个 RGBA16F 附件。第一个写线性场景颜色和正视深，第二个写 `giReceiver(p,n,v,base,rough,metal,ao)`。不参与追踪的像素写零。结束主目标后，在 `End` 之前调用 `ResolveCamera(graph,color,material,tmp,width,height,camera)`，tmp 是同尺寸独立的 RGBA16F 目标，输出仍在 color。自定义投影使用低层 `Resolve` 传入相机基向量和投影缩放。参见 [场景](../blackengine-template-fps/window/src/Station.wang) 和 [合成](../blackengine-template-fps/window/src/Post.wang)。
- 屏幕追踪在半分辨率执行，沿视深寻找交点并细化，按粗糙度和深度过滤。屏外和遮挡处回退到体素辐射场。普通路径直接使用世界空间追踪。平面捕获只支持一个平面，不递归。

## 范围和验收

间接漫反射使用有限体素内的近似各向同性辐射。小于单元尺寸的薄壁、极小发光体、掠射角和快速运动可能产生漏光、细节损失或闪烁。体素材质为代表色，无法保留全部纹理细节。该路径未覆盖硬件三角形光追、超大场景流送、透明折射和多层镜面递归。其他图形后端需要单独适配。

从引擎根目录执行以下命令。设备测试需要桌面 GL 上下文、可渲染半浮点纹理和深度缓冲，混合反射还需要双颜色附件。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 test RealtimeGi RealtimeGiMesh RealtimeGiScene
pwsh -NoProfile -File ./packages/BlackEngine-RealtimeGI/test.ps1
pwsh -NoProfile -File ./packages/blackengine-template-fps/run.ps1 -Mode smoke
pwsh -NoProfile -File ./packages/blackengine-template-fps/measure-gi.ps1
```
