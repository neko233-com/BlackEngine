#requires -Version 7.7
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
Set-StrictMode -Version Latest
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/multiselect-$([guid]::NewGuid().ToString('N'))").FullName
$project="$out/场景 QA"
"Multiselect evidence: $out"
$previous=$env:LOCALAPPDATA
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
function Sample([Drawing.Bitmap]$Bmp,[int]$X,[int]$Y) {
    $data=[byte[]]::new(13*13*3)
    $i=0
    for ($a=$X-6;$a -le $X+6;++$a) {
        for ($b=$Y-6;$b -le $Y+6;++$b) {
            $c=$Bmp.GetPixel($a,$b)
            $data[$i++]=$c.R; $data[$i++]=$c.G; $data[$i++]=$c.B
        }
    }
    return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))
}
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Multiselect.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) { throw 'Disposable project creation failed' }
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $scene="$project/assets/main.scene"
    if ((Get-Item -LiteralPath "$project/assets").LinkType -or (Get-Item -LiteralPath $scene).LinkType) {
        throw 'Expected a plain disposable scene'
    }
    # Deliberately unsorted stable IDs, interleaved matches and different Y/Z.
    $fixture=@'
{
  "format":"be.scene/1",
  "camera":{"eye":[3.6,3.6,6.2],"target":[0,0.55,0],"fov":41},
  "sun":{"direction":[-0.35,-1,-0.65],"intensity":0.85,"ambient":0.32},
  "nodes":[
    {"id":7,"name":"Tag A","mesh":"cube","rgb":"FF2107","position":[-3,0.2,0.04],"scale":[0.74,0.62,0.74],"yaw":0.12},
    {"id":1,"name":"Pine","mesh":"cube","rgb":"0AD421","position":[-1.5,0.4,0],"scale":[0.74,0.74,0.74]},
    {"id":9,"name":"Tag B","mesh":"cube","rgb":"1849FF","position":[0,0.52,-0.15],"scale":[0.74,0.86,0.74],"yaw":-0.27},
    {"id":0,"name":"Pear","mesh":"cube","rgb":"FFD420","position":[1.5,0,0],"scale":[0.74,0.74,0.74]},
    {"id":4,"name":"Tag C","mesh":"cube","rgb":"F414D9","position":[3,0.25,0.06],"scale":[0.74,0.74,0.74]}
  ]
}
'@
    [IO.File]::WriteAllText($scene,$fixture)
    $files=@($scene,"$project/assets/game.graph.json","$project/game.settings.json","$project/player.settings.json","$project/src/gameplay.wang")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out 2>&1 | Tee-Object -FilePath "$out/main.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/main.log" -SimpleMatch 'Multiselect HWND PASS')) {
        throw "Native multiselect test failed: $out/main.log"
    }
    foreach ($tool in 'Move','Rotate','Scale') {
        if (!(Select-String -LiteralPath "$out/main.log" -SimpleMatch "Gizmo HWND PASS $tool ")) {
            throw "Missing HWND capture/release test for $tool"
        }
    }
    if (((Get-FileHash -LiteralPath $files).Hash -join ':') -cne $before) { throw 'Unexpected project write' }
    $centers=@{}
    foreach ($line in Select-String -LiteralPath "$out/main.log" -Pattern '^ROI (\d+) (\d+) (\d+)$') {
        $rc=$line.Matches[0].Groups
        $centers.Add($rc[1].Value,@([int]$rc[2].Value,[int]$rc[3].Value))
    }
    $ids='7','1','9','0','4'
    if ($centers.Count -ne $ids.Length) { throw 'Missing projected positions' }
    Add-Type -AssemblyName System.Drawing
    $pixels=[ordered]@{}
    $shots=@('range','multi','hidden','isolated','restored','blocked','transform','duplicate')
    foreach ($tool in 'Move','Rotate','Scale') {
        $shots+="$tool-preview","$tool-cancel","$tool-commit"
    }
    foreach ($name in $shots) {
        $bmp=[Drawing.Bitmap]::new("$out/$name.bmp")
        try {
            if ($bmp.Width -ne 1920 -or $bmp.Height -ne 1080) { throw "Not Full HD: $name" }
            $bmp.Save("$out/$name.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($name -notin 'range','transform','duplicate') {
                $pixels[$name]=[ordered]@{}
                foreach ($id in $ids) {
                    $pt=$centers[$id]
                    $x=$pt[0]
                    # Avoid the active drag ray/axis, whose highlight
                    # intentionally disappears at release.
                    if ($id -eq '4' -and $name -match '^(Rotate|Scale)-') { $x+=15 }
                    $pixels[$name][$id]=Sample $bmp $x $pt[1]
                }
            }
        } finally { $bmp.Dispose() }
    }
    $pixels | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/pixels.json"
    foreach ($id in $ids) {
        $selected=$id -in '7','9','4'
        if ($pixels.multi[$id] -cne $pixels.restored[$id] -or $pixels.multi[$id] -cne $pixels.blocked[$id] -or
            ($pixels.hidden[$id] -cne $pixels.multi[$id]) -ne $selected -or
            ($pixels.isolated[$id] -ceq $pixels.multi[$id]) -ne $selected) {
            throw "Incorrect group visibility at ID $id : $out/pixels.json"
        }
        foreach ($tool in 'Move','Rotate','Scale') {
            if ($pixels["$tool-preview"][$id] -cne $pixels["$tool-commit"][$id]) {
                throw "$tool preview and release disagree at ID $id : $out/pixels.json"
            }
        }
        if (($pixels['Move-preview'][$id] -cne $pixels['Move-cancel'][$id]) -ne $selected) {
            throw "Unexpected moved/cancelled group pixels at ID $id : $out/pixels.json"
        }
    }
    "Multiselect WGL PASS: filtered ranges, Ctrl Scene picks, group visibility, Inspector and W/E/R transactions, save/restore, duplicate/delete, undo and redo. $out"
} finally { $env:LOCALAPPDATA=$previous; Pop-Location }
