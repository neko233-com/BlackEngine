# 2D 精灵着色器

[shader2d](../packages/shader2d/src/Shader2d.wang) 提供描边、受击闪色、溶解、乘色和透明度，可在同一次精灵绘制中组合。适用于 Wang 程序已有的 `gui.Ui` 窗口与 `gui.Texture` 图集。实测 Windows x64（WGL）、macOS arm64（Apple M4 / OpenGL）与 Linux x64（X11 / llvmpipe），使用 wang-gui v0.3.3，GLSL 1.20。未接入游戏玩家、D3D12、WebGPU 或移动端后端。

## 查看效果

在仓根使用 PowerShell 7.7。首次准备依赖按[工作区指南](unified-editor.md#升级编辑器-gui-依赖)核对锁定标签。测试脚本先核对本地缓存，不会自动下载。

```powershell
pwsh -NoProfile -File ./tools/test-shader2d.ps1
pwsh -NoProfile -File ./tools/test-shader2d.ps1 -Outline 2 -Flash 132 -Dissolve 72
```

脚本运行两项单元测试的解释器和 native 版本，再按当前主机平台检查锁定的 wang-gui 是否有对应原生后端：有后端时以独立消费者身份编译[示例](../packages/shader2d/examples/gallery/src/main.wang)，在真实窗口绘制[参考图集](../assets/sprites.png)，第一帧取 16 个固定像素，检查图集边界、透明区域、描边、闪色、溶解的三个区间、混合、原点与裁剪、后续普通绘制；第二帧按命令行参数显示四组对照，并覆盖 `build/shots/shader2d-probe.png` 和 `build/shots/shader2d.png`。当前 wang-gui 锁定版在 Windows（WGL）、macOS arm64（Cocoa/NSOpenGL）与 Linux x64（X11/GLX）实机验证通过。无对应宿主后端的主机会跳过 GPU 像素阶段，仍执行 2+2 单元测试并输出 `platform` 与 `gpu=unavailable` 原因；传入 `-RequireGpu` 可在无后端主机上直接失败。

## 接入其他 Wang 工程

参照[示例清单](../packages/shader2d/examples/gallery/wang.toml)和[锁文件](../packages/shader2d/examples/gallery/wang.lock)，把 `fx` 的 path 指向 `packages/shader2d`，消费者和库的 gui 使用相同 Git 标签与锁定提交。下例假定调用方已有窗口 v 和纹理 t，源图块位于 (96, 0)，大小 32 × 32。

```wang
import gui;
import fx;
@Version("1")

fn example(v:gui.Ui,t:gui.Texture){
    const s=fx.create(v);
    if(s.error!=""){Io.Println(s.error);return;}
    const o=fx.options();
    o.outline=1;
    o.outlineColor=0xa4ffde;
    o.flash=96;
    gui.begin(v);
    Assert(fx.draw(v,s,t,o,96,0,32,32,16,24,128,128));
    gui.present(v);
    Assert(fx.release(v,s));
}
```

连续绘制时，每个窗口创建一次 s 并复用，另用 `gui.texture_for(v,path)` 加载直通 Alpha 的纹理。只在 `gui.begin(v)` 与 `gui.present(v)` 之间调用 draw，避免嵌套其他网格、着色器和图集批次。退出前用 `fx.release(v,s)` 和 `gui.release_texture_for(v,t)` 释放资源，再关闭窗口。上下文重建后重新创建资源。

## 参数与边界

`options()` 返回独立的 Options 实例，字段均为 int64。`valid(o)` 检查范围，不修改参数。

| 字段 | 取值 | 默认值 | 作用 |
| --- | --- | --- | --- |
| tint | RGB，0 到 0xffffff | 0xffffff | 原色逐通道相乘 |
| opacity | 0 到 255 | 255 | 整体不透明度 |
| flash、flashColor | 0 到 255、RGB | 0、0xffffff | 乘色后向目标色插值 |
| outline、outlineColor | 0 到 4、RGB | 0、0x42e8ff | 按源纹素半径扩展轮廓 |
| dissolve | 0 到 255 | 0 | 0 关闭，255 完全消失 |
| edge、edgeColor | 0 到 255、RGB | 24、0xffb442 | 溶解阈值上方的亮边区间与颜色 |

`draw(v,s,t,o,sx,sy,sw,sh,x,y,w,h)` 使用左上角原点。前四个整数指定图集内的源像素矩形，后四个指定当前 GUI 原点下的目标像素矩形，宽高均须为正。点采样，沿用当前裁剪。越界源矩形、参数错误、已释放或其他窗口的资源返回 false。零透明度和完全溶解返回 true 并跳过提交。

轮廓只在源矩形内部绘制，不读取相邻图块。素材边缘请留足透明像素，半径 2 时每侧至少留 2 个源像素。半径越大，透明区邻域采样越多。溶解按图块内纹素坐标计算，移动时保持图案。调用方控制动画时间，库不读取墙钟或随机数。
