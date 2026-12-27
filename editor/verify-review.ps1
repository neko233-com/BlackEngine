#requires -Version 7.7
param([string]$Engine="$PSScriptRoot/..",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item $Engine).FullName
$old=$env:WANG_EXE
$oldProfile=$env:LOCALAPPDATA
Push-Location $PSScriptRoot
try {
    $env:WANG_EXE=$Wang
    $out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/review-$([guid]::NewGuid().ToString('N'))").FullName
    $project="$out/Demo"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE){throw 'Create failed'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    [void][IO.Directory]::CreateDirectory("$project/Editor/Commands")
    Copy-Item -LiteralPath examples/Editor/wang.toml -Destination "$project/Editor"
    Copy-Item -LiteralPath examples/Editor/Commands/Report.wang -Destination "$project/Editor/Commands/report.wang"
    $rows=@(
        'BEUI1'
        'review|green|Dropdown|Review|画面审查|left'
        'entry|green|Find|Find object|查找对象|group:review'
        'scene|green|Scene|Scene view|场景视图|group:review'
        'devices|blue|Devices|Device preview|设备预览|group:review'
        'report|gold|Run|Shot checklist|镜头检查清单|group:review'
    )
    [IO.File]::WriteAllText("$project/Editor/toolbar.beui",($rows -join "`n").Replace('|',"`t")+"`n")
    [void][IO.Directory]::CreateDirectory("$project/build/feed")
    Add-Type -AssemblyName System.Drawing
    $png="$project/assets/0-panel.png"
    $bmp=[Drawing.Bitmap]::new(32,32)
    $g=[Drawing.Graphics]::FromImage($bmp)
    try {
        $g.Clear([Drawing.Color]::FromArgb(38,59,88))
        $g.DrawRectangle([Drawing.Pens]::Cyan,0,0,31,31)
        $g.DrawRectangle([Drawing.Pens]::LightSteelBlue,3,3,25,25)
        $g.FillRectangle([Drawing.Brushes]::Orange,1,1,4,4)
        $g.FillEllipse([Drawing.Brushes]::SteelBlue,13,13,6,6)
        $bmp.Save($png,[Drawing.Imaging.ImageFormat]::Png)
    } finally {$g.Dispose();$bmp.Dispose()}
    $hash=(Get-FileHash $png).Hash
    if ((Get-FileHash "$Engine/src/ui/Slice.wang").Hash -ne (Get-FileHash src/Slice.wang).Hash) {throw 'Runtime and editor geometry drift'}
    $build=Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Review.wang' -OutDir "$out/bin" -Root $PSScriptRoot -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeProcess $build.Exe.FullName @($project,$Engine,$out) 180 -SlotWaitSeconds 30 -EditorShell | Tee-Object -FilePath "$out/report.log"
    if (!(Select-String -LiteralPath "$out/report.log" -SimpleMatch 'Review PASS')){throw 'UI validation failed'}
    if ((Get-FileHash $png).Hash -ne $hash) {throw 'Unexpected PNG edit'}
    foreach ($file in Get-ChildItem "$out/*.bmp"){
        $pic=[Drawing.Bitmap]::new($file.FullName)
        try {$pic.Save("$out/$($file.BaseName).png",[Drawing.Imaging.ImageFormat]::Png)}
        finally {$pic.Dispose()}
    }
    if ((Get-FileHash "$out/sliced.png").Hash -eq (Get-FileHash "$out/tiled.png").Hash) {throw 'Identical views'}
    "Review evidence $out"
} finally {$env:WANG_EXE=$old;$env:LOCALAPPDATA=$oldProfile;Pop-Location}
