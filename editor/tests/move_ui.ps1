#requires -Version 7.7
# HWND-only move actions. -Players compares all exports against a
# separate world-space reference and never installs anything.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Players,[switch]$AllowForeground)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
& "$PSScriptRoot/require-foreground.ps1" -AllowForeground:$AllowForeground
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/move-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Move evidence: $out"
$app="$out/移动 QA"
$scene="$app/assets/main.scene"
$oldProfile=$env:LOCALAPPDATA
$oldWang=$env:WANG_EXE
function ProtectedFiles {
    (Get-ChildItem -File -Force -Recurse -LiteralPath $app | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw 'Unexpected link in fixture' }
        if ($_.FullName -ne [IO.Path]::GetFullPath($scene)) {
            $_.FullName+':'+(Get-FileHash -LiteralPath $_.FullName).Hash
        }
    }) -join [Environment]::NewLine
}
function Encode($value) { ConvertTo-Json -InputObject $value -Compress -Depth 16 }
function ReadScene { Get-Content -LiteralPath $scene -Raw | ConvertFrom-Json -AsHashtable -DateKind String }
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/MoveUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'move-ui')
    $protected=ProtectedFiles
    $source=ReadScene
    # A +1 Local XY step from the active child gives +Y,+Z in world space.
    # The follower inherits the opposite rotation and a different scale.
    $q=[Math]::PI/2
    $left=[ordered]@{id=901;name='Left';mesh='empty';position=@(-2,0,0.25);scale=@(1,2,1);yaw=$q}
    $sample=[ordered]@{id=902;name='Follower';parent=901;mesh='cube';rgb='FF9C63';position=@(0,0.375,0);scale=@(0.5,0.25,0.5);yaw=(-$q)}
    $right=[ordered]@{id=903;name='Right';mesh='empty';position=@(1,0,0.25);scale=@(2,2,2);yaw=(-$q)}
    $target=[ordered]@{id=904;name='Active';parent=903;mesh='cube';rgb='89A5FC';position=@(0,0.375,0);scale=@(0.25,0.25,0.25)}
    $template=$source.nodes
    $source.nodes=@($left,$sample,$right,$target)+$template
    [IO.File]::WriteAllText($scene,(Encode $source))
    $original=(Get-FileHash -LiteralPath $scene).Hash
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out $mode | Tee-Object -FilePath "$out/$mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "Move HWND PASS $mode")) {
            throw "Native move probe failed ($LASTEXITCODE): $out/$mode.log"
        }
        if ((ProtectedFiles) -cne $protected) { throw "Non-scene project change: $mode" }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') {
            if ($hash -ceq $original) { throw 'No edit saved' }
            $saved=$hash
        } elseif ($hash -cne $saved) { throw 'Reopen changed saved scene' }
    }
    $sample.position=@(-1,0.875,0);$target.position=@(0.5,0.875,0)
    if ((Encode (ReadScene)) -cne (Encode $source)) { throw 'Unexpected edits to source scene' }

    # Verify that hit-tested points actually had their expected color on
    # the GPU surface; do not accept invisible handles or mirrored axes.
    Add-Type -AssemblyName System.Drawing
    function Point([string]$name) {
        $line=Select-String -LiteralPath "$out/edit.log" -Pattern "^$name (\d+) (\d+)$" | Select-Object -First 1
        if (!$line) { throw "Missing $name coordinates" }
        [int]$line.Matches[0].Groups[1].Value
        [int]$line.Matches[0].Groups[2].Value
    }
    function CheckInk([string]$name,[int]$rgb) {
        $x,$y=Point $name
        foreach ($dx in -2..2) {
            foreach ($dy in -2..2) {
                if (($bmp.GetPixel($x+$dx,$y+$dy).ToArgb() -band 0xffffff) -eq $rgb) { return }
            }
        }
        throw "Missing $name pixel near ($x,$y) in $label"
    }
    $cx,$cy=Point 'Follower'
    $samples=[ordered]@{}
    $rest=0,0xff6567,0x72dc8d,0x579dff,0x305d96,0x38764d,0x984043,0xe7eff9
    $frames='global','local','perspective','cancel','preview','saved','reopen'
    $frames+=0..7|ForEach-Object { "hover$_" }
    foreach ($label in $frames) {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($label -in 'global','local') { CheckInk "Arrow $label" 0xff6567 }
            if ($label -eq 'local') {
                CheckInk 'Plane 4' 0x305d96
                CheckInk 'Plane 5' 0x38764d
            }
            if ($label -eq 'perspective') { CheckInk 'Plane 6' 0x984043 }
            if ($label -match '^hover([0-7])$') {
                # Every other handle must return to its resting color; 0 is
                # the sample over the toolbar, with no highlighted handle.
                $active=[int]$Matches[1]
                foreach ($handle in 1..7) {
                    $ink=$rest[$handle]
                    if ($handle -eq $active) {
                        $ink=if ($handle -in 4..6) { 0xb27c2c } else { 0xffcf70 }
                    }
                    CheckInk "Hover $handle" $ink
                }
            }
            if ($label -in 'cancel','preview','saved','reopen') {
                $pixels=foreach ($dx in 2..4) {
                    foreach ($dy in 3..5) { ($bmp.GetPixel($cx+$dx,$cy-$dy).ToArgb() -band 0xffffff).ToString('x6') }
                }
                $samples[$label]=$pixels -join ','
            }
        } finally { $bmp.Dispose() }
    }
    $samples|ConvertTo-Json|Set-Content -LiteralPath "$out/pixels.json"
    if ($samples.cancel -eq $samples.preview -or $samples.preview -ne $samples.saved -or $samples.saved -ne $samples.reopen) {
        throw "Follower pixel mismatch in $out/pixels.json"
    }
    "PASS: rendered axes, passive hover and restoration, plane colors and follower preview/commit/reopen"
    if ($Players) {
        $env:LOCALAPPDATA=$oldProfile
        # Remove both parents, supply independent final poses and recook.
        $sample.Remove('parent');$sample.position=@(-2,1.75,1.25);$sample.scale=@(0.5,0.5,0.5);$sample.yaw=0
        $target.Remove('parent');$target.position=@(1,1.75,1.25);$target.scale=@(0.5,0.5,0.5);$target.yaw=(-$q)
        $source.nodes=@($sample,$target)+$template
        Copy-Item -Recurse -LiteralPath "$app/assets/models" -Destination "$out/models"
        [IO.File]::WriteAllText("$out/world.scene",(Encode $source))
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        & "$Engine/tools/cook-scene.ps1" -Scene "$out/world.scene" -Tint $plan.MainTint -OutFile "$out/world.bemesh"
        $expected=(Get-FileHash -LiteralPath "$out/world.bemesh").Hash
        $report=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $app -Evidence $out
        $report|ConvertTo-Json|Set-Content -LiteralPath "$out/players.json"
        if ($report.copies -ne 4 -or $report.format -cne 'BE2' -or $report.sha256 -cne $expected) {
            throw "Player geometry differs from reference $expected"
        }
        # Decode the two cube vertex streams independently of either cooker.
        # The other three exports already matched this Web payload bytewise.
        $bytes=[IO.File]::ReadAllBytes("$out/players/web/base.bemesh")
        $offset=21*4
        if ($source.Contains('behavior')) { $offset+=99*4 }
        foreach ($cube in $sample,$target) {
            $color=[Convert]::ToInt32($cube.rgb,16)
            foreach ($vertex in 1..36) {
                if ([BitConverter]::ToSingle($bytes,$offset+24) -ne $color) { throw "Wrong material on $($cube.name)" }
                foreach ($axis in 0..2) {
                    $center=[BitConverter]::ToSingle($bytes,$offset+28+4*$axis)
                    $point=[BitConverter]::ToSingle($bytes,$offset+4*$axis)
                    if ($center -ne $cube.position[$axis] -or [Math]::Abs($point-$center) -ne 0.25) {
                        throw "Wrong world pose: $($cube.name) vertex $vertex axis $axis"
                    }
                }
                $offset+=44
            }
        }
        if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $saved) {
            throw 'Packaging modified the source project'
        }
        "PASS: four exports match independent world-space BE2 $expected"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
