# BlackEngine 架构与路线

## 定位

对标 Unity 7 URP 的**能力**，不复制其 API 与历史包袱。纯 Wang 实现，依赖 Wang 的原生 AOT、无 GC 所有权模式、DLL import 与 `.wanglib` 热更。

竞品对照（能力维度，不是功能清单抄写）：

| 能力 | Unity 7 URP | BlackEngine |
|---|---|---|
| 渲染管线 | 可切换 SRP（URP/HDRP） | 单一显式管线，pass 显式声明，不保留 built-in |
| 脚本层 | C# + IL2CPP | Wang 解释器 + Cranelift AOT |
| 热更 | HybridCLR / Addressables 补丁 | `.wanglib` 模块替换 + `hot var` 字段级迁移 |
| 内存 | Boehm/增量 GC | 无 GC：所有权 + 帧内 arena |
| 跨平台 | 编辑器驱动导出 | `wang build-bin --target windows/linux/macos/android/ios` |
| 窗口/GPU | 自带后端 | `extern` 绑宿主 API，Win32 优先 |

## 模块划分

```
kernel      scheduler, time, frame stats          (已实现)
scene       Entity/Transform/相机/层可见性         (已实现，扁平结构)
math        Vec3/Mat4/四元数                       (Vec3 已实现)
render      渲染图：RenderPass、资源表、批处理      (规划)
asset       .beasset 打包、异步加载                (规划)
input       键鼠/触摸/手柄，宿主事件泵             (规划)
host        Win32/Android/iOS 平台绑定层           (规划)
script      Wang 模块装载、热更、状态迁移          (语言侧已具备)
```

## 渲染路线（对齐 URP 能力）

1. **Pass 显式化**：`OpaquePass`、`ShadowPass`、`TransparentPass`、`PostPass` 各自声明读写资源，禁止隐式全局状态。
2. **相机栈**：多相机、每相机 cull mask（已具备数据模型）、overlay 相机叠加。
3. **无 built-in 包袱**：没有"旧管线还要能跑"的兼容分支，所有材质走同一套 shader 接口。
4. **批处理**：静态合批 + GPU instancing 由 render graph 决定，不做运行时魔法。
5. **后端**：D3D12（Windows 首发）→ Vulkan（Linux/Android）→ Metal（macOS/iOS）。后端通过 `extern` 绑定，不污染 kernel。

## 无 GC 约束落地

- 帧内分配全部走帧 arena，帧末整体重置；跨帧对象显式长寿池。
- Wang 所有权检查（`wang check --ownership`）拦下 use-after-move，引擎不使用隐式共享可变状态。
- 字符串/容器在热路径上避免逐帧新建；本轮 Wang 已回收字符串字面量与插值临时值，"每帧一次 `let s = \"...\"` 泄漏"的模式已在 AOT 侧收敛到常量级。

## 热更路径

- 引擎模块编译为 `.wanglib`；宿主装载新模块 → 字段级状态迁移 → 旧模块卸载。
- 与 HybridCLR 的差别：不需要 IL2CPP 中间层，也不需要反射补丁；语言层直接支持模块替换与 `hot var` 迁移。
- 边界（当前 `[planned]`）：按单 module 增量替换、AOT 侧插件状态迁移。

## 里程碑

- M0（当前）：kernel + scene 数据结构 + 可见性 + 测试可跑通。
- M1：Win32 窗口 + D3D12 清屏三角形，帧循环跑在 AOT 产物上。
- M2：render graph + 材质/Shader 接口 + 静态合批。
- M3：Cranelift AOT 全量引擎构建，Android（NDK）/ iOS（Xcode）交叉产物。
- M4：`.wanglib` 热更插件宿主 + 编辑器工具链（场景编辑、资源导入）。
