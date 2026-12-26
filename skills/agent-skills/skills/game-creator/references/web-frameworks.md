# Web 游戏框架与战斗接入

先在 `package.json`、锁文件、导入和构建产物里查实际依赖。用户说 PixelJS 时区分 `@pixeljs/core`、`pixi.js` 和旧版 [Pixel.js](https://rastating.github.io/pixel.js/faq/)。三者入口和时钟不同。已有项目以依赖为准，新项目明确采用的包名与理由。通用触控、画布、音频和实机检查见 [Web 指南](web.md)。

## 选择一条路径

| 需求 | 可先试 | 先验证什么 |
|---|---|---|
| 少量交互元素、棋盘、短篇解谜 | 原生 Canvas 2D + DOM | 动画、文字与拾取是否仍适合手动维护 |
| 低分辨率像素画、调色板和固定更新 | PixelJS `@pixeljs/core` | WASM 及音频资源可加载，整数缩放与触摸对齐 |
| 大量二维精灵、复杂 UI、自有规则与碰撞 | PixiJS `pixi.js` | 图集与滤镜成本、输入命中、显存和资源释放 |
| 2D 平台、地图、需要场景与物理整合 | Phaser `phaser` | 碰撞体、场景重启、物理与战斗谁负责判定 |
| 2.5D 真三维场景、自定美术管线、共享无头规则 | Three.js `three` | 正交或透视镜头、深度遮挡、目标拾取、GPU 资源归属 |
| 需要更多一体化三维场景能力、相机与交互 | Babylon.js `@babylonjs/core` | 模型加载、相机输入、场景切换和目标设备性能 |

在真实 3D 世界中约束移动平面时，优先试 Three.js 或 Babylon.js。复用二维战斗规则可将模型坐标映射到 XZ 水平面，独立检查高差、前景遮挡与碰撞。只需要等距绘制和图层排序时采用二维方案即可。跨端移植保留规则与协议，替换输入、视图、音频和资源适配。不要让同一画面同时运行多套主循环。

## 两种时钟接法

在 [MVC 与 ECS 边界](frameworks.md) 中，控制器负责调度。每次 `tick()` 消费新命令，保持连续移动，单次按键只取一次。将这一步产生的事件追加到表现队列。若一帧补算三步，先后收集三次事件，即使只显示最后一份姿态。网络权威模式下客户端按约定频率发输入，模拟由服务端推进。收到多个快照时也要保留中间反馈，按局、事件、目标和表现通道去重。

**宿主已有固定步**　当规则频率与宿主一致，每次固定回调推进一次，绘制单独读取状态。例见 PixelJS。

**宿主按渲染帧更新**　将间隔统一为毫秒送入一个累加器。下面的离线示例限制一次最多六步，主动丢弃过长间隔，避免恢复窗口时瞬间跳过危机。按项目替换预算，权威端另外定义过载和重新同步策略。

```js
function makeClock(tick, hz = 30) {
  let units = 0
  return {
    reset() { units = 0 },
    frame(ms) {
      if (!Number.isFinite(ms) || ms < 0) return
      units += Math.min(ms * hz, 6000)
      while (units >= 1000) {
        units -= 1000
        tick()
      }
    }
  }
}
```

停止时清空按住状态和未消费的离散输入。重新进入前调用 `reset()`，也重置间隔的起算时间。局部测试用相同的**逐 Tick 命令序列**，分别输入 100 次 10 ms 和 20 次 50 ms。两者在 30 Hz 均应推进 30 步，结果与命中次数相同。

## 依赖对应的接入点

### PixelJS

以 [`@pixeljs/core` 0.0.6 包说明](https://www.npmjs.com/package/@pixeljs/core/v/0.0.6) 与其 `dist/api/types.d.ts` 为例。先查项目安装版本，再对照 [官方入口](https://pixeljs.com/core/)。

- 在可获得焦点的画布上 `await createEngine({ canvas, width: 320, height: 180, updateHz: 30 })`。逻辑分辨率独立于 CSS 视口。测试资源从子路径部署时的 WASM、音频与工作线程路径。
- `engine.start({ update, draw })` 的同步 `update(dt)` 已是固定步，dt 为秒。每步读取 `engine.input.isDown('KeyD')` 等连续量和 `wasPressed` 等边沿，提交一次。键盘先确保画布可聚焦。触点已按游戏像素报告，避免再乘设备像素比。
- 在 `draw()` 绘制，资源创建和释放放在绘制回调外。验证 `pause()`、`resume()` 前后的操作不会黏住，卸载时 `await engine.dispose()`。跨 Tick 短按和窗口失焦分别测。

### PixiJS 8

- [Application](https://pixijs.com/8.x/guides/components/application) 用 `new Application()` 后 `await app.init({ resizeTo: container })`。为实体建立 ID 到 Sprite 的映射，绑定 `app.ticker.add(onFrame)`，在回调中 `clock.frame(ticker.deltaMS)` 后刷新表现。[`deltaTime`](https://pixijs.com/8.x/guides/components/ticker) 是缩放后的帧量，不能直接当毫秒用。检查变速与间隔限制的作用范围。
- 对选中对象设置 `eventMode` 和命中区域。拖动移出对象后丢失更新时检查 [v8 的 globalpointermove](https://pixijs.com/8.x/guides/components/events) 与取消事件。切场景解除 Ticker 回调和对象监听，再按所有权销毁对象。共享图集最后一个使用者退出后才释放。

### Phaser

- 用 [Scene](https://phaser.io/oss/docs/phaser/concepts/scenes) 的 `preload/create` 装载与绑定，主玩法场景的 `update(time, delta)` 把 delta 毫秒送给累加器。并行 HUD Scene 只读结果。区分暂停、休眠、停止和销毁，重启时验证外部监听已在 shutdown 阶段解绑。
- 选择 [Arcade Physics](https://phaser.io/oss/docs/phaser/concepts/physics/arcade) 时核对其固定步配置。若判定归独立 ECS，物理只提供约定的接触信息或视觉响应。用多次重叠回调验证一次施放对同一目标只生效约定次数。

### Three.js

- [Three.js 侧重三维呈现](https://threejs.org/manual/pages/game.html)。用一个 `renderer.setAnimationLoop` 或已有调度器，按相邻时间戳之差推进累加器。更新实体实例、相机、场景和 HUD，在同一帧做投影与渲染。指针先扣去实际视口偏移，再按 [Web 拾取](web.md) 投到合法平面或可交互物。
- 规则层保存可序列化数据。避免用 Mesh、动画回调、着色器时间或粒子碰撞结算伤害。卸载时停止循环、解除指针与尺寸监听。场景移除后仍需跟踪和 [释放几何体、材质和纹理](https://threejs.org/manual/pages/cleanup.html)，共用资源按所有者处理。

### Babylon.js

- 让 [`engine.runRenderLoop`](https://doc.babylonjs.com/setup/starterHTML) 持有渲染回调。用 `engine.getDeltaTime()` 获取间隔毫秒，先推进本地规则或同步快照，再 `scene.render()`。不要在场景的另一个渲染钩子推进同一战局。
- 通过 [`scene.onPointerObservable`](https://doc.babylonjs.com/features/featuresDeepDive/scene/interactWithScenes) 将拾取结果映射为目标 ID，检查相机控制与摇杆的手势冲突。保留观察者句柄，退出时移除，停止对应渲染回调，按所有权释放场景与引擎。

### Canvas 2D

- [requestAnimationFrame](https://developer.mozilla.org/en-US/docs/Web/API/Window/requestAnimationFrame) 的回调参数是时间戳。首帧建立基准，后续只传差值给累加器。按绘制顺序的逆序处理重叠拾取，优先判界面与遮罩。键盘焦点、指针捕获与重置路径均由宿主实现。
- 退出时取消动画帧并解除监听。检查 CSS 尺寸、缓冲区尺寸和相机逆变换只有一层在做像素比换算。长局后检查画布、音频节点和监听器数量。

## 新增或升级框架时

留一条可重放的局部检查，覆盖一次输入、一次有效结算、一次退出重进。记录包名与锁定版本、时间来源和单位、渲染入口、拾取坐标、资源所有人、Web 构建限制。新增指南时附官方 API 和项目实测边界。完整测试与视觉验收留到所有约定功能完成后。
