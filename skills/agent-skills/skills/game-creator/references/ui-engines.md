# 各引擎的 UI 适配接入点

按工程锁定的引擎与 UI 包选择一节。先查 [视口和输入](platforms.md)，文字策略见 [自适应排版](adaptive-text.md) 和 [变化高亮](text-motion.md)。下文给出接入建议和局部检查方法，目标版本、设备与实测结果在项目中另记。

## 先确定谁有权改尺寸

1. 按设计图找出不可遮挡区域，在屏幕、有效游戏视口、UI 根容器、控件本地之间写明原点、轴向、比例和偏移。相机决定世界可见范围，UI 根节点只应用一次安全边距。已有宿主裁掉的区域不再重复扣减。
2. 让父级分配可用宽度，文字在此约束内换行，子级上报内容高度，父级再排后续项。每个轴指定一个尺寸所有者。宽度、文本、语言、字体或缩放变化时合并更新，布局稳定后重算命中区、滚动范围和导航顺序。
3. 保留焦点的业务 ID。布局切换或列表重建后，恢复到仍可见、可操作的同一项，否则选相邻可用项。取消旧指针捕获，避免把旋转前的按下与旋转后的抬起拼成一次点击。文本输入期间暂停对应游戏快捷键。
4. 固定外层布局与命中框，在内层绘制差值、颜色或短暂缩放。由有序状态变化触发一次，字体重载、窗口变化和重新绑定不重播。减少动态效果时显示静态符号与最终值。

局部检查可让奖励行由“邮票 99”变成“限时航路委托奖励邮票 1,000”。操作按钮保持可达，数字末端对齐。放不下时切为上下两行。变化过程中切换窗口尺寸、字号和输入设备，核对文字、焦点、命中位置和实际发奖次数。

## 编辑器项目

| 路径 | 接入与更新顺序 | 局部复现和通过条件 |
|---|---|---|
| Godot 4 | 外层 [Control](https://docs.godotengine.org/en/stable/classes/class_control.html) 定锚点和边距，内部 [Container](https://docs.godotengine.org/en/stable/tutorials/ui/gui_containers.html) 管位置与尺寸。[Label](https://docs.godotengine.org/en/stable/classes/class_label.html) 设 `autowrap_mode`，给标题有限宽，金额按行尾对齐。重排后读取最终尺寸，面板可见再对目标调用 `grab_focus()`。缩放动画放入独立子节点 | 缩窄窗口，展开两行标题后用手柄上下切换。焦点框随新高度移动，确认只触发当前行 |
| Unity uGUI + TMP | 用 Canvas Scaler 管参考尺寸，满屏根节点将 [Screen.safeArea](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Screen-safeArea.html) 的像素矩形映射为父级锚点。先扣图标和按钮宽度，再用 [GetPreferredValues](https://docs.unity3d.com/ja/Packages/com.unity.textmeshpro%403.0/api/TMPro.TMP_Text.GetPreferredValues.html) 按文本区可用宽度预估高度。避免 Layout Group 和 Content Size Fitter 在同一轴相互驱动 | 横竖屏来回切换、替换回退字体。确认行高收放、不累加边距，点击视觉边缘仍命中 |
| Unity UI Toolkit | 用 Flex 分配行列，用 [GeometryChangedEvent](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/UIElements.GeometryChangedEvent.html) 读取排版后边界。仅在布局条件跨界时切换样式，避免每次回调重写尺寸。屏幕安全区左下原点转到左上原点时先算 `top = Screen.height - safeArea.yMax`，再映射到面板单位 | 调整面板缩放并拖动窗口跨过换行点，布局能稳定下来，按钮与焦点框不偏移 |
| Cocos Creator 3.8 | [Widget](https://docs.cocos.com/creator/3.8/manual/en/ui-system/components/editor/widget.html) 约束外框宽度，[Label](https://docs.cocos.com/creator/3.8/manual/en/ui-system/components/editor/label.html) 选 `RESIZE_HEIGHT` 自算高度，父级 [Layout](https://docs.cocos.com/creator/3.8/manual/en/ui-system/components/editor/layout.html) 排列。通常等待布局生效，确需同帧读取时在子项测量完成后调用 `updateLayout()` | 在滚动列表末尾把一行替换成长文本，末项仍可滚到并点击。回池重用时无残留高亮 |
| Unreal Engine 5 UMG | 用 [Safe Zone](https://dev.epicgames.com/documentation/en-us/unreal-engine/umg-safe-zones-in-unreal-engine) 包住交互内容。锚点贴合父容器，DPI 缩放后给 Text Block 明确换行宽度。动态插入子项且当帧必须取得期望尺寸时才用 [ForceLayoutPrepass](https://dev.epicgames.com/documentation/en-us/unreal-engine/API/Runtime/UMG/UWidget/ForceLayoutPrepass)，实际命中仍看最终排列几何。动画优先改内部渲染变换 | TV 安全区和掌机小屏各开关一次菜单。最后一项可导航，关闭后焦点返回，游戏没有收到同一次确认 |

## Web 与混合渲染

按 [Web 框架](web-frameworks.md) 选择现有方案。长篇文本、输入法、滚动和可访问菜单优先评估 DOM。需要随镜头遮挡、像素对齐或大量短标签时再权衡场景绘制。双层方案统一焦点、坐标和事件消费规则。

| 路径 | 接入与更新顺序 | 局部复现和通过条件 |
|---|---|---|
| DOM / Canvas 2D | DOM 用 `minmax(0,1fr) auto` 给名称与数字分栏，名称允许收缩。用 [ResizeObserver](https://developer.mozilla.org/en-US/docs/Web/API/ResizeObserver) 监听实际容器，合并读写。[字体就绪](https://developer.mozilla.org/en-US/docs/Web/API/FontFaceSet/ready) 后复测。Canvas 用最终字体逐行测宽，命中框与绘制共用布局结果。软键盘场景核对 [VisualViewport](https://developer.mozilla.org/en-US/docs/Web/API/VisualViewport) 和输入框实际位置 | 先显示回退字体，再载入正式字体并唤起输入法。确认输入行和提交键可见，候选词确认不触发游戏动作 |
| PixiJS 8 | [TextStyle](https://pixijs.download/release/docs/text.TextStyle.html) 设置 `wordWrap` 和 `wordWrapWidth`，按新文本局部边界调整容器。数值末端用右锚点固定，外层按钮维护本地 [hitArea](https://pixijs.com/8.x/guides/components/events)。高亮动画改变内层颜色或变换，避免反复生成文字纹理 | 在画布缩放后点击两行按钮的四角。标题变化时命中框同步，强调动画期间仍可点击 |
| PixelJS | [@pixeljs/core 0.0.6](https://www.npmjs.com/package/@pixeljs/core/v/0.0.6) 的 `dist/api/types.d.ts` 定义 `engine.measureText(text, font)`，用与 `graphics.text` 相同的位图字体，末端对齐用 `x = right - width`。它按码元占格，先验证字库覆盖，复杂排版可交 DOM。输入已是游戏像素 | 切换整数缩放、混合中英文和大数。缺字可辨、末位稳定，触点不重复乘设备像素比 |
| Phaser | 监听 [Scale Manager](https://docs.phaser.io/api-documentation/class/scale-scalemanager) 的尺寸变化，按逻辑视口分配 HUD 宽度。用 [Text.setWordWrapWidth](https://docs.phaser.io/api-documentation/class/gameobjects-text) 调整文字，再更新按钮背景与交互区域。区分仅 CSS 等比缩放和游戏逻辑尺寸变化 | 分别在留边和可变视口中切全屏，点按钮边缘与黑边，只有按钮内命中一次 |
| Three.js + DOM | 相机与世界矩阵更新后，用 [Vector3.project](https://threejs.org/docs/pages/Vector3.html) 将锚点副本转成标准化设备坐标。相对覆盖层把有效视口表示为 CSS 像素矩形，取 `left + (x+1)*width/2`、`top + (1-y)*height/2`。剔除相机背后与越界点，另查场景遮挡。投影定位和高亮缩放分两层 | 在高像素比和分屏模式下让两个角色交叉。血条不遮脸，提示动画结束不跳位，装饰层不拦截场景指针 |
| Babylon.js GUI | [TextBlock](https://doc.babylonjs.com/features/featuresDeepDive/gui/gui) 限宽后组合 `textWrapping` 与 `resizeToFit`，由内容决定高度。明确全屏 GUI 和世界网格 GUI 各自的逻辑尺寸，核对纹理缩放及拾取映射 | 调低渲染分辨率，长文本仍换行，按钮文字和可点区域保持一致 |

只检查本项目实际使用的路径。发现问题时，保留修复前后的同条件截图，标明是布局测量、编辑器预览、浏览器还是目标设备。完整回归时机见 [QA](qa.md)。
