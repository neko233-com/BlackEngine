# BlackEngine-template-FPS

纯 Wang 的小型战术撤离射击 demo，参考《三角洲行动》这类现代军事 FPS 的单局任务节奏：进场交战、取得情报、抵达撤离点。`src/Fps.wang` 提供固定 tick 玩法状态，`window/` 接入桌面窗口、键鼠输入、程序化第一人称场景和战术小地图。示例场景用几何图形绘制，不需要额外美术包。

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode play
```

按键：WASD 移动/横移，Q/E 转向，Tab 切换瞄准，Shift 冲刺（K 切换），左键或空格开火，R 换弹，F 互动，Esc 退出。任务流程是先清除正前方守卫，再到情报点互动，最后抵达撤离点互动。系统语言自动覆盖简体中文、繁体中文和英文。

玩法 API：`New()` 创建任务状态，`state.Step(input)` 推进一个模拟 tick，`Demo()` 回放完整撤离。`tests/Fps.test.wang` 覆盖命中、护甲、冲刺、碰撞、换弹、情报门槛和确定性回放。

```powershell
pwsh -NoProfile -File ./run.ps1 -Mode verify
pwsh -NoProfile -File ./run.ps1 -Mode smoke
```

`verify` 在 VM 和 native 两种后端运行 FPS、SLG、模拟经营玩法测试，并编译窗口入口；`smoke` 打开全 HD 窗口并保存截图。`wang-gui v0.4.0` 固定在 `window/wang.lock`。

英文说明见 [README.md](README.md)。
