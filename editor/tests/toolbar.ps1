#requires -Version 7.7
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
$engine=(Get-Item "$root/..").FullName
$out=[IO.Directory]::CreateDirectory("$root/build/toolbar-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/Game"
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$w=Resolve-EditorCompiler
"Evidence: $out"
$old=$env:WANG_EXE
$oldProfile=$env:LOCALAPPDATA
Push-Location $root
try {
    $env:WANG_EXE=$w
    & "$engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    [IO.File]::WriteAllText("$project/.editor-disposable","test")
    [void][IO.Directory]::CreateDirectory("$project/Editor/Commands")
    Copy-Item -LiteralPath "$root/examples/Editor/wang.toml" -Destination "$project/Editor"
    foreach ($id in 'report','other','extra','invisible') {
        Copy-Item -LiteralPath "$root/examples/Editor/Commands/Report.wang" -Destination "$project/Editor/Commands/$id.wang"
    }
    $rows=@(
        'BEUI1'
        'report|gold|Run|Review|报告|left'
        'other|green|Run|Count|计数|right'
        'extra|neutral|Run|Check|检查|menu'
        'invisible|blue|Run|Hidden|隐藏|hidden'
        'classic|blue|Find|Search|查找|top'
    )
    $catalog="$project/Editor/toolbar.beui"
    [IO.File]::WriteAllText($catalog,($rows -join "`n").Replace('|',"`t")+"`n")
    $hash=(Get-FileHash $catalog).Hash
    $build=Invoke-BeBuildBin -Wang $w -Entry 'tests/Toolbar.wang' -OutDir "$out/bin" -Root $root -LockedEditor -RequireOwnership -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300 -SlotWaitSeconds 30
    [void][IO.Directory]::CreateDirectory("$out/bin/fonts")
    Copy-Item "$guiRoot/fonts/private/*.ttf" "$out/bin/fonts"
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeProcess $build.Exe.FullName @($project,$engine,$out) 90 -SlotWaitSeconds 30 -EditorShell | Tee-Object -FilePath "$out/test.log"
    if (!(Select-String -LiteralPath "$out/test.log" -SimpleMatch 'PASS static top')) {throw 'Native tool test failed'}
    if ($hash -cne (Get-FileHash -LiteralPath $catalog).Hash) {throw 'Static toolbar changed'}
    Add-Type -AssemblyName System.Drawing
    $bmp=[Drawing.Bitmap]::new("$out/layout.bmp")
    try { $bmp.Save("$out/layout.png",[Drawing.Imaging.ImageFormat]::Png) } finally { $bmp.Dispose() }
} finally {
    Pop-Location
    $env:WANG_EXE=$old
    $env:LOCALAPPDATA=$oldProfile
}
