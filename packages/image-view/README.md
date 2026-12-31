# Image View

BlackEngine 可选 Wang 组件。把第二台相机的画面、静态图或暂停时的快照画到另一张 `image.Image`，可用于小地图、监控面板和头像。基础包直接复用仓库的 [RGB 与深度缓冲](../../src/core/Image.wang)，不引入窗口依赖。以本地路径引用时保留与引擎源码的相对位置。

```toml
[dependencies]
iv = { path = "../BlackEngine/packages/image-view" }
```

## 相机到画面

在初始化时创建 `const feed=iv.Camera(256,256);`、`const style=iv.View();` 和 `const stats=pipe.RenderStatsNew();`，检查 `feed.ok`。把这三个对象保存在应用状态里。以下是刷新和显示代码，`level`、`mapCamera` 是引擎场景与相机，`hud` 是现有的目标图像。完整离线示例见 [Island.wang](examples/Island.wang)。

```wang
if(iv.Wants(feed)){
    image.Clear(feed.back,25,39,52);
    pipe.RenderScene(level,mapCamera,feed.back,stats);
    Assert(iv.Publish(feed));
}
style.circle=true;
if(feed.serial>0){
    Assert(iv.Display(hud,feed,style,16,16,160,160));
}
```

- `Publish` 交换前后缓冲并递增 `serial`，不复制像素。第一次发布前 `Display` 和 `Grab` 返回 false。渲染失败不调用 `Publish`，下一次写入前清空 `back` 的颜色和深度。
- 设置 `feed.paused=true` 保留最后一帧。调用 `iv.Request(feed)` 请求下一次刷新，连续请求合并，成功发布一次后回到暂停。设置 `paused=false` 恢复连续刷新。
- 跨发布持有快照时，用 `iv.Grab(feed,saved)` 复制到同尺寸独立图像，包含深度。直接读取 `feed.front` 只适用于当前帧。双缓冲由同一线程依次写入和显示，不提供线程同步。
- 现成的渲染结果可直接调用 `iv.Draw(hud,source,style,x,y,w,h)`。绘制仅混合 RGB，目标深度不变。源、目标与相机缓冲应独立创建。不要改写内部列表和尺寸。

## 裁切和遮罩

默认把整图最近邻缩放到目标矩形。坐标原点在左上，右边界与下边界不包含在内。部分超出画布时只绘制相交区域，保留原有采样位置。源图、目标图、绘制区域和遮罩各自要求边长 1–65536、面积不超过 16777216 像素。实际内存随缓冲面积增长。

| 需求 | 操作 |
| --- | --- |
| 选取图集区域 | `iv.Crop(style,sx,sy,sw,sh)`，在绘制时检查源边界。四个 0 恢复整图 |
| 保持比例居中填满 | `iv.Cover(style,source,w,h)`，设置源裁切。换尺寸后重算 |
| 正圆或圆角 | `style.circle=true` 取短边为直径，`style.radius=24` 设置目标像素圆角，边缘用像素覆盖率过渡 |
| 自定义 alpha 图 | `iv.MaskAlpha(style,w,h,bytes,false)` 读取单通道。每像素四个 RGBA 字节时使用 `iv.MaskRgba`，仅取最后一通道 |
| 自定义明暗图 | `iv.MaskLuma(style,maskImage,false)` 按 RGB 权重 77、150、29 取亮度，白色可见 |
| 多层叠加 | 各遮罩、形状和 `style.opacity` 按 0–255 相乘。末参 true 反转该层。用 `style.masks.Clear()` 清除图片遮罩 |

遮罩导入时拷贝一次，按目标矩形独立缩放。参数不合法返回 false，不追加残缺图层。每帧直接复用样式和图层。若要按形状命中，在 `iv.Accepts(style,source,w,h)` 通过后，用 `iv.Coverage(style,localX,localY,w,h)` 取当前局部点可见度，范围外返回 0。

## 可选 Windows WGL 纹理

[gpu 子包](gpu/src/Texture.wang) 单独依赖锁定的 wang-gui。调用方持有原生窗口 `ui`。在初始化时保留 `const stream=tex.Stream();`，在同一窗口的绘制阶段、其它网格或区域批次之外使用。仅当相机帧、样式或上传尺寸变化时调用 `tex.Upload(ui,stream,feed.front,style,160,160)`，成功后用 `tex.Paint(ui,stream,16,16,160,160)` 重复显示。销毁该窗口前用 `tex.Release(ui,stream)` 释放纹理及内存。检查每次布尔返回值。

适配器在 CPU 生成直通 alpha 的 RGBA 数据，复用暂存内存和纹理，同尺寸走 `glTexSubImage2D`。要求 wang-gui 默认的客户内存上传环境，不绑定像素解包缓冲。这里不包含 GPU 离屏相机或零拷贝渲染。

## 复验

从 BlackEngine 根目录执行。默认仅测 CPU。可选参数增加 WGL 适配器的内存暂存测试，需要本地已锁定的 GUI。两条命令都不开窗口。

```powershell
pwsh -NoProfile -File ./packages/image-view/test.ps1
pwsh -NoProfile -File ./packages/image-view/test.ps1 -WithWglStaging
```

本机带暂存测试解释器和 native 各 5 项通过。原生示例向 `build/shots/image-view.png` 输出 792×464 预览，两次真实场景渲染展示已保存的透视图和俯视图的四种遮罩，RGB 帧哈希为 `-2773775950054263`。已核对 RGBA 通道顺序、透明度、暂存复用和释放。另通过[编辑器首帧测量](../../editor/docs/editor-bench.md)验证了 WGL 首次上传、同纹理更新与遮罩像素。其他 GPU 后端未验证。

## Wang 1.0.11 当前 CPU 模型验收

本次仅现有 View 源码与原 4 项 CPU 测试的导入别名，通过官方语义工具迁移 111 处：源码 ImageBuffer 21，测试 ViewImageBuffer 42、ImageViewModel 48。首次测试别名重名的 E_REFACTOR_NAME 原始证据保留，改为唯一别名后两项官方预览及应用均成功。原有断言、模型逻辑、相对根目录 Image/Png/Deflate 所有者和所有包/根清单字节不变。

官方 Wang1.0.11 Mac ARM64 CWANG=0，私有无依赖根目录验收图保留原相对路径（非产品清单修改）；strict 所有权模型86/4、测试92/5 均零诊断。原 4 项双缓冲/暂停/快照、形状交集、RGBA/亮度、采样裁切用例 Source/WBC/Native 各4/4（12次），验收 SHA256 343693ba82049635b24963fd5ec2c9f168b5adcb9965326600e867dc9bfcc8e4。未运行上文旧 test.ps1（其默认亦构建 Island）、Island/Pipeline、WGL 或窗口路径。上文此前本机示例及暂存测试属历史记录，与本次当前 CPU 验收不同。命名独立 Git 子目录安装暂缓：只读核查官方 Wang1.0.11 冻结源码 commit4491d07（loader.rs blob911faf98，713–723：安装包文件必须通过本包边界 admit_file；local_boundary.rs blob471e6d4e，86–113：禁止 ParentDir 越过包根；manifest/graph.rs blobc82da8fd，733–735：安装图不允许 path 依赖）。View 现有 ../../../src/core/Image.wang 超出 packages/image-view 子目录，不能视为独立安装图。不进行无意义的安装重试、伪造锁或复制父级源码；未运行命名安装，结论为源码边界静态审计。现有引擎根 CPU 源码验收有效；未来独立包需另行设计唯一 Image/Core 所有者与真实声明依赖。不宣称独立包/发布、实际 GPU/设备、完整渲染或性能。
