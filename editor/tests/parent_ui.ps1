#requires -Version 7.7
# Native HWND authoring and save/reopen. -Players also checks four exports
# against a separately authored, parent-free world-space reference.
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
$out=[IO.Directory]::CreateDirectory("$root/build/parent-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Parenting evidence: $out"
$app="$out/父子 QA"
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
function Lines($bmp,[int]$top) {
    # Measure both borders, so a sibling insertion line cannot pass.
    $pixels=0
    foreach ($y in $top,($top+23)) {
        for ($x=64;$x -lt 164;$x++) {
            if (($bmp.GetPixel($x,$y).ToArgb() -band 0xffffff) -eq 0x69b9ff) { $pixels++ }
        }
    }
    $pixels
}
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ParentUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'parent-ui')
    $protected=ProtectedFiles
    $source=ReadScene
    $unchanged=Encode $source
    # Two deliberately different scale factors (vertical vs horizontal).
    # The first drop also changes order, while the second moves the whole pair.
    $base=[ordered]@{id=901;name='Base';mesh='cube';rgb='89A5FC';position=@(-1,0.5,0);scale=@(0.5,0.25,0.5)}
    $arm=[ordered]@{id=902;name='Arm';mesh='cube';rgb='40DBC4';position=@(0,1,0);scale=@(0.5,0.5,0.5)}
    $tip=[ordered]@{id=903;name='Tip';mesh='cube';rgb='FF9C63';position=@(1,1.75,0);scale=@(0.5,0.25,0.5)}
    $template=$source.nodes
    $source.nodes=@($base,$tip,$arm)+$template
    [IO.File]::WriteAllText($scene,(Encode $source))
    $original=(Get-FileHash -LiteralPath $scene).Hash
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out $mode | Tee-Object -FilePath "$out/$mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "Parent HWND PASS $mode")) {
            throw "Native parent probe failed: $out/$mode.log"
        }
        if ((ProtectedFiles) -cne $protected) { throw "Non-scene project change: $mode" }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') {
            if ($hash -ceq $original) { throw 'No edit saved' }
            $saved=$hash
        } elseif ($hash -cne $saved) { throw 'Reopen changed saved scene' }
    }
    $actual=ReadScene
    if (($actual.nodes[0..2].id -join ',') -cne '901,902,903' -or $actual.nodes[1].parent -ne 901 -or
        $actual.nodes[2].parent -ne 902 -or $actual.nodes[0].yaw -ne 0.5) { throw 'Saved tree mismatch' }
    $actual.nodes=@($actual.nodes | Select-Object -Skip 3)
    if ((Encode $actual) -cne $unchanged) { throw 'Template objects or scene metadata changed' }
    Add-Type -AssemblyName System.Drawing
    $samples=[ordered]@{}
    foreach ($label in 'before','target','tree','header','moved','saved','reopen') {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            $samples[$label]=@((Lines $bmp 214),(Lines $bmp 142))
        } finally { $bmp.Dispose() }
    }
    $samples | ConvertTo-Json | Set-Content -LiteralPath "$out/borders.json"
    foreach ($label in $samples.Keys) {
        $expected=switch ($label) { target {'200,0'} header {'0,200'} default {'0,0'} }
        if (($samples[$label] -join ',') -cne $expected) { throw "Drop target border mismatch: $label" }
    }
    'PASS: attach, subtree move, cycle rejection, detach, undo/redo, parent edits, GPU picks, save/reopen and markers'
    if ($Players) {
        $env:LOCALAPPDATA=$oldProfile
        # Independent oracle: the original relative distances are 0, 1, 2
        # along +X. Rotate all three around (0,0.5,0) after translation.
        $c=[Math]::Cos(0.5);$s=[Math]::Sin(0.5)
        $base.position=@(0,0.5,0);$arm.position=@($c,1,(-$s));$tip.position=@((2*$c),1.75,(-2*$s))
        foreach ($node in $base,$arm,$tip) { $node.yaw=0.5 }
        $source.nodes=@($base,$arm,$tip)+$template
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
        if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $saved) {
            throw 'Packaging modified the source project'
        }
        "PASS: four artifacts match the parent-free BE2 reference $expected"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
