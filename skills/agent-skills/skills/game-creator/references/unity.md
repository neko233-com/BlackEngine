# Unity 实现与验收

## 确认兼容性

1. 以包含 `Assets/`、`Packages/`、`ProjectSettings/` 的目录为根。读取 `ProjectSettings/ProjectVersion.txt`、`Packages/manifest.json` 与 `packages-lock.json`，确认编辑器版本、测试框架、渲染管线、输入和资源包。
2. 查当前构建目标、启动场景、质量级别、脚本后端、程序集定义、已有测试与 CI。若有多个渲染管线资产，检查当前平台实际启用的质量设置。
3. 用匹配的已安装编辑器。工程已被占用时用当前编辑器的测试面板或隔离副本，避免并行打开同一工程、删除锁或擅自升级项目。未能启动时继续做代码、配置与引用检查，并注明限制。

## 按空间模式落地

先按 [空间约定](dimensions.md) 确认物理世界。2D 和 3D 的碰撞体及查询分别配套，同一交互只由一处结算。

- **2D**　用 `SpriteRenderer`、正交相机和 `Collider2D`。统一每单位像素数与精灵枢轴，在交互平面取得世界坐标后用 `Physics2D` 查点。多对象重叠时明确候选排序，分别核对渲染层和碰撞层。
- **2.5D**　用 3D 场景、固定机位与 `Collider`。横版刚体可约束深度轴，弯曲轨道用沿线坐标驱动。检查 Animator 根运动和碰撞是否带来离面位移。正交相机可见高度为 `2 × orthographicSize`，变更宽高比后复查岔口可见范围。
- **3D**　按项目选择 `CharacterController` 或刚体控制移动，避免与动画重复写位置。由实际渲染相机的 [ScreenPointToRay](https://docs.unity3d.com/6000.0/Documentation/ScriptReference/Camera.ScreenPointToRay.html) 生成射线，用 `Physics.Raycast` 明确层与触发器策略，验证高低层遮挡、相机贴墙和角色触达距离。

## 从脚本到场景

- 复用现有模块布局。新切片可把规则放进普通 C# 类，场景组件收集输入、维护引用和驱动视听。按依赖方向划分程序集，运行时代码不能依赖编辑器专用程序集。
- `ScriptableObject` 保存技能和航标定义，局内油量保存在独立状态实例。存档使用稳定内容 ID，并通过平台适配层读写。不要持久化场景对象的运行时实例号。
- 输入沿用现有 Input System 或旧输入方案。按下事件先入队，物理变化在固定步处理，表现随后更新。确认点击 UI 不会同时触发世界操作，暂停时能恢复焦点。
- 按启停周期配对订阅和退订。测试对象回池、场景重载与再次进入 Play Mode，尤其关注关闭 Domain Reload 后残留的静态状态。
- 航标 Prefab 绑定模型、交互范围、灯光、声音和配置，关卡实例设置唯一 ID。动画可驱动反馈时机，实际耗油由规则层一次性确认。用编辑器或项目已有工具维护场景、Prefab 与 `.meta` 引用。
- 资源按项目既有方式加载并配对释放。异步完成时检查请求是否仍属于当前关卡。退回标题后检查旧关卡对象、资源句柄与事件订阅是否仍存活。

## 分层测试

| 层级 | 测什么 | 通过依据 |
|---|---|---|
| EditMode | [共用点灯用例](engineering.md)、零油、存档迁移、重复 ID | 每一步状态、拒绝原因、事件数量正确 |
| PlayMode | 实例化实际 Prefab，触发输入，离场后再进，读档续玩 | 扣费一次，HUD 和灯光一致，旧场景不再响应 |
| 目标设备 | 从构建启动，切后台，再回游戏，完成投递 | 无缺失引用、粉色材质、卡死或进度丢失 |

已安装 Unity Test Framework 且有对应测试程序集时，可以在 Test Runner 分别运行。下面是 PowerShell 批处理示例，`UNITY_EDITOR` 指定编辑器可执行文件绝对路径，当前目录为工程根。按项目框架版本核对[命令行选项](https://docs.unity3d.com/Packages/com.unity.test-framework@1.4/manual/reference-command-line.html)。

```powershell
$output = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
foreach ($mode in 'EditMode','PlayMode') {
  $xml = Join-Path $output.FullName "$mode.xml"
  $log = Join-Path $output.FullName "$mode.log"
  & $env:UNITY_EDITOR -batchmode -projectPath "$PWD" -runTests -testPlatform $mode -testResults $xml -logFile $log | Out-Host
  if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $xml)) { throw "Inspect $log" }
  [xml]$report = Get-Content -Raw -LiteralPath $xml
  $summary = $report.'test-run'
  if ($summary.result -ne 'Passed' -or [int]$summary.passed -lt 1) { throw "Inspect $xml" }
}
```

核对 XML 中实际运行的用例名、跳过项和失败堆栈。缺失测试、编译失败、许可证或模块不可用要单列。涉及渲染的用例保留图形环境。构建按现有预设或 CI 入口执行。

## 定位差异

- 编辑器正常而目标机失败，依次查场景是否打包、资源目录与远端版本、平台宏、序列化、AOT 和代码裁剪，保留首条异常及调用栈。
- 卡顿先在目标设备采样 Profiler，区分 GC 分配、物理或脚本尖峰、加载等待。用 Frame Debugger 查透明叠绘与额外绘制。优化后同路线复跑，再以接近发布的构建确认预算。
- 交付时列出变动的脚本、场景与 Prefab、版本、测试报告和实际运行平台。脚本编译成功只能证明编译环节。
