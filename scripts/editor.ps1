#requires -Version 7.7
param([Parameter(Position=0)][string]$Project=$env:BLACKENGINE_PROJECT)
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot
. "$PSScriptRoot/guard.ps1"
$exe="$root/editor/dist/BlackEngine-Editor.exe"
if ([IO.File]::Exists("$root/BlackEngine-Editor.exe")) { $exe="$root/BlackEngine-Editor.exe" }
if ($Project -eq 'build') { & "$root/editor/build.ps1"; return }
if ($Project -eq 'smoke') {
    & "$root/editor/build.ps1"
    Add-Type -AssemblyName System.Drawing
    $run=New-BeRunCache
    try {
        foreach ($id in 'demo2d','demo3d') {
            $path=Join-Path $run.FullName $id
            & "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $path | Out-Null
            $capture=[IO.Directory]::CreateDirectory("$($run.FullName)/capture-$id").FullName
            Invoke-BeProcess $exe @('--engine',$root,'--project',$path,'--smoke',$capture) 90
            $bmp=[Drawing.Bitmap]::new("$capture/scene.bmp")
            try {
                if ($bmp.Width -lt 1920 -or $bmp.Height -lt 1080) {
                    throw "Editor capture $($bmp.Width)x$($bmp.Height) below Full HD. Use a larger desktop for visual checks."
                }
                $colors=[Collections.Generic.HashSet[int]]::new()
                for ($x=7; $x -lt $bmp.Width; $x+=23) {
                    for ($y=7; $y -lt $bmp.Height; $y+=23) { [void]$colors.Add($bmp.GetPixel($x,$y).ToArgb()) }
                }
                if ($colors.Count -lt 12) { throw "Blank or incomplete editor frame for $id" }
                $shots=[IO.Directory]::CreateDirectory("$root/build/shots")
                $bmp.Save("$shots/editor-$id.png",[Drawing.Imaging.ImageFormat]::Png)
                "$id smoke passed ($($bmp.Width)x$($bmp.Height)) $shots/editor-$id.png"
            } finally { $bmp.Dispose() }
        }
    } finally { Close-BeRunCache $run }
    return
}
if (!$Project) {
    Add-Type -AssemblyName System.Windows.Forms
    $picker=[Windows.Forms.FolderBrowserDialog]::new()
    try {
        $picker.Description='选择包含 blackengine.project.json 的 2D 或 3D 工程'
        $picker.ShowNewFolderButton=$false
        if ($picker.ShowDialog() -ne 'OK') { return }
        $Project=$picker.SelectedPath
    } finally { $picker.Dispose() }
}
$folder=Get-Item -LiteralPath $Project
if (!$folder.PSIsContainer -or ![IO.File]::Exists("$($folder.FullName)/blackengine.project.json")) {
    throw "Missing blackengine.project.json under $Project"
}
if (![IO.File]::Exists($exe)) { & "$root/editor/build.ps1" }
Invoke-BeProcess $exe @('--engine',$root,'--project',$folder.FullName) 28800
