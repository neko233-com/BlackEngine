#requires -Version 7.7
# Native HWND authoring and save/reopen. -Players also checks four exports
# against a separately authored, parent-free world-space reference.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Players)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/branch-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Branch editing evidence: $out"
$app="$out/分支 QA"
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
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/BranchUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'branch-ui')
    $protected=ProtectedFiles
    $source=ReadScene
    $unchanged=Encode $source
    # 901 -> 902 starts on the left. Relative to Dock (903), an unchanged
    # local paste creates a second pair three units right and 0.5 units up.
    $base=[ordered]@{id=901;name='Base';mesh='cube';rgb='40DBC4';position=@(-2,0.5,0);scale=@(0.5,0.5,0.5)}
    $tip=[ordered]@{id=902;name='Tip';mesh='cube';rgb='FF9C63';position=@(2,2,0);scale=@(1,1,1);parent=901}
    $dock=[ordered]@{id=903;name='Dock';mesh='cube';rgb='89A5FC';position=@(3,0.5,0);scale=@(1,1,1)}
    $template=$source.nodes
    $source.nodes=@($base,$tip,$dock)+$template
    [IO.File]::WriteAllText($scene,(Encode $source))
    $original=(Get-FileHash -LiteralPath $scene).Hash
    if ($Players) {
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        & "$Engine/tools/cook-scene.ps1" -Scene $scene -Tint $plan.MainTint -OutFile "$out/original.bemesh"
    }
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out $mode | Tee-Object -FilePath "$out/$mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "Branch HWND PASS $mode")) {
            throw "Native branch probe failed: $out/$mode.log"
        }
        if ((ProtectedFiles) -cne $protected) { throw "Non-scene project change: $mode" }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') {
            if ($hash -ceq $original) { throw 'No edit saved' }
            $saved=$hash
        } elseif ($hash -cne $saved) { throw 'Reopen changed saved scene' }
    }
    $actual=ReadScene
    if (($actual.nodes[0..4].id -join ',') -cne '901,902,903,904,905' -or $actual.nodes[1].parent -ne 901 -or
        $actual.nodes[3].parent -ne 903 -or $actual.nodes[4].parent -ne 904) { throw 'Saved branch mismatch' }
    foreach ($i in 0..2) {
        if ((Encode $actual.nodes[$i]) -cne (Encode $source.nodes[$i])) { throw "Changed original node $i" }
    }
    $actual.nodes=@($actual.nodes | Select-Object -Skip 5)
    if ((Encode $actual) -cne $unchanged) { throw 'Template objects or scene metadata changed' }
    Add-Type -AssemblyName System.Drawing
    foreach ($label in 'duplicate','cycle','cut','copy','menu','world','local','saved','reopen') {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try { $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $bmp.Dispose() }
    }
    'PASS: folded clipboard, both paste spaces, cut, cycle rejection, duplicate, delete, history, GPU pick and reopen'
    if ($Players) {
        $env:LOCALAPPDATA=$oldProfile
        # Independent reference with no parent IDs or transform inheritance.
        $tip.Remove('parent');$tip.position=@(-1,1.5,0);$tip.scale=@(0.5,0.5,0.5)
        $copy=[ordered]@{id=904;name='Base (1)';mesh='cube';rgb='40DBC4';position=@(1,1,0);scale=@(0.5,0.5,0.5)}
        $leaf=[ordered]@{id=905;name='Tip';mesh='cube';rgb='FF9C63';position=@(2,2,0);scale=@(0.5,0.5,0.5)}
        $source.nodes=@($base,$tip,$dock,$copy,$leaf)+$template
        Copy-Item -Recurse -LiteralPath "$app/assets/models" -Destination "$out/models"
        [IO.File]::WriteAllText("$out/world.scene",(Encode $source))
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
        $growth=$report.bytes-(Get-Item -LiteralPath "$out/original.bemesh").Length
        if ($growth -ne 24*33*4) { throw "Expected 24 additional BE2 triangles, got $growth bytes" }
        "PASS: four artifacts, 24 more triangles, parent-free BE2 reference $expected"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
