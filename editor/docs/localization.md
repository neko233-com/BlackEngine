# 编辑器语言与工作区

工作区首次启动按系统语言（`zh-CN`、`zh-TW`、`en`）选择界面；显式偏好保存在当前用户的 `%LOCALAPPDATA%\BlackEngine-Editor.ini`（或 macOS `~/Library/Application Support/BlackEngine-Editor.ini`）的 `[Workspace]`、`Language` 字段，支持 `zh-CN`、`zh-TW`、`en`，写入字体时保留已选语言。顶部 Check 左边的 **中文 / EN** 在简体中文与英文间切换；CanvasDesigner 的 **窗口 → 语言** 可在 `zh-CN → zh-TW → en` 间循环预览并同步字体渲染语言，不改动草稿或项目。路径不可用时只改变本窗口；缺失或未知值回退系统语言。不会自动改项目、重新启动游戏或翻译标题、节点、设备数据、Agent 命令和外部日志。切换时保留草稿；打开搜索弹层后先按 Esc 收起。

工具栏和检查器使用石墨灰与蓝色，危险操作仍以暖色提示。游戏工程的 F5 是普通运行；F6 或 **2× F6** 需单独确认可信工程，双开主机由 dual-game-views 定义。默认独立模式中 P1、P2 分别控制两个实例，方块停止两者。[联机模式](desktop-review.md#本机联机双开)下任一席退出会结束整组。双开确认与代码热更确认互相独立。

## 原生回归

在仓库根目录执行以下 pwsh 7 命令。探针使用临时偏好和模板副本，向实际窗口发送按键和鼠标消息；只验证双开请求与控制事件，不用这个探针证明游戏进程已启动。

```powershell
. ./tools/wang.ps1
$w = Get-Wang
$b=(Resolve-Path ../BlackEngine).Path
$o=Join-Path $pwd ("build\locale-"+[guid]::NewGuid().ToString("N"))
[IO.Directory]::CreateDirectory("$o\prefs") | Out-Null
pwsh -NoProfile -File "$b/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project "$o\Green"
[IO.File]::WriteAllText("$o\Green\.editor-disposable","yes")
& $w test tests
& $w test tests --native
& $w build-bin tests/LocalWindow.wang --backend native --no-plugins -o "$o\bin"
$old=$env:LOCALAPPDATA
try {
    $env:LOCALAPPDATA="$o\prefs"
    foreach($tag in "en","zh-CN"){
        & "$o\bin\BlackEngine-Editor.exe" "$o\Green" $b $o $tag
        if($LASTEXITCODE){throw "Probe failed: $tag"}
    }
} finally {$env:LOCALAPPDATA=$old}
```

两次进程分别检查英文冷启、切换后中文重启、草稿与日志未改变、设备列表和双开控制，截图为 `$o\en.bmp`、`$o\zh-CN.bmp` 及对应 `-devices.bmp`。

## 编辑器自绘字体

在 Edit → Font 选择 BlackEngine Sans 或 BlackEngine Serif，设置键为 `[Workspace] Typeface`。不依赖系统中是否已安装 Noto。两款均随包安装，仅在进程内注册，按字形索引绘制，不做系统补字。详见 [操作和覆盖范围](desktop-review.md)。
