# 战后领牌

从 BlackEngine 根目录进入本示例即可单独构建。四个可选库都通过 Git 标签 `v0.1.0` 引入，`wang.lock` 同时锁定间接依赖 `wang-json`。复制示例时保留清单和锁文件。引擎根包、编辑器和默认模板均无新增依赖。

一次遭遇中，Input 将宿主传入的 Space 映射到 Collect。Inventory 检查牌组是否放得下两张 Comet，容量不足时保留全部奖励，腾出空间后需重新按键。领取成功后，Camera2D 将世界坐标投影到屏幕，Tween 在 240 ms 内把牌移到牌组图标。输入按 16 ms 固定步推进，表现层使用独立的毫秒参数。示例在控制台输出坐标，未连接窗口、键盘或 GPU。

## 本机复现

在 PowerShell 7 中从 BlackEngine 根目录运行。首次准备需访问公开 Git 仓库。已有匹配的本机缓存时可跳过 `get --update`。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./examples/optional-gameplay
try {
    Invoke-BeProcess $w @('get','--update') 120
    Invoke-BeProcess $w @('run','src/main.wang') 30
    Invoke-BeProcess $w @('test','tests/Reward.test.wang','-j','1') 60
    Invoke-BeProcess $w @('test','tests/Reward.test.wang','-j','1','--native') 90
    Invoke-BeProcess $w @('build-bin','src/main.wang','--backend','native','--no-plugins','-o','build/reward') 120
    $exe = 'card-reward'
    if ($IsWindows) { $exe += '.exe' }
    Invoke-BeProcess (Join-Path $PWD "build/reward/$exe") @() 30
} finally {
    Pop-Location
}
```

macOS 上 VM 和 native 各通过 3 个用例，覆盖单次领取、容量不足后重试、移镜与动画端点。VM 和 AOT 程序均输出

```text
reward=collected cards=2 from=240.0,120.0 mid=504.0,264.0 to=592.0,312.0
```

## 已知限制

独立的 `Invoke-BeProcess $w @('check','src/main.wang') 30` 在当前编译器的严格所有权检查中失败。11 处诊断均来自锁定版本的依赖，涉及 Input 的状态查询、Inventory 的查找函数、Tween 的监听器存储和 wang-json 的对象访问。未修改缓存或关闭所有权检查。升级到修复版本时应更新标签并检查锁文件差异。Windows 和 Linux 未验证。
