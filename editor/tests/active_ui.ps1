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
$out=[IO.Directory]::CreateDirectory("$root/build/active-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Activation evidence: $out"
$app="$out/启用 QA"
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
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/ActiveUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'active-ui')
    $protected=ProtectedFiles
    $source=ReadScene
    $unchanged=Encode $source
    # 901 is an empty parent; 902 is on by default and 903 explicitly off.
    # The independent root 904 must survive all edits and export.
    $group=[ordered]@{id=901;name='Group';mesh='empty';position=@(1,0,0);scale=@(1,1,1)}
    $tip=[ordered]@{id=902;name='Tip';mesh='cube';rgb='FF9C63';position=@(1,2,0);scale=@(0.5,0.5,0.5);parent=901}
    $left=[ordered]@{id=903;name='Left';mesh='cube';rgb='89A5FC';position=@(-3,1.5,0);scale=@(0.5,0.5,0.5);parent=901;active=$false}
    $keep=[ordered]@{id=904;name='Keep';mesh='cube';rgb='40DBC4';position=@(-1,0.5,0);scale=@(0.5,0.5,0.5)}
    $template=$source.nodes
    $source.nodes=@($group,$tip,$left,$keep)+$template
    [IO.File]::WriteAllText($scene,(Encode $source))
    $original=(Get-FileHash -LiteralPath $scene).Hash
    if ($Players) {
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        & "$Engine/tools/cook-scene.ps1" -Scene $scene -Tint $plan.MainTint -OutFile "$out/original.bemesh"
    }
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out $mode | Tee-Object -FilePath "$out/$mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "Active HWND PASS $mode")) {
            throw "Native activation probe failed: $out/$mode.log"
        }
        if ((ProtectedFiles) -cne $protected) { throw "Non-scene project change: $mode" }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') {
            if ($hash -ceq $original) { throw 'No edit saved' }
            $saved=$hash
        } elseif ($hash -cne $saved) { throw 'Reopen changed saved scene' }
    }
    $actual=ReadScene
    foreach ($index in 0..3) {
        $entry=$actual.nodes[$index]
        if ($index -eq 0) {
            if ($entry.active -isnot [bool] -or $entry.active) { throw 'Parent did not save active:false' }
            $entry.Remove('active')
        }
        if ((Encode $entry) -cne (Encode $source.nodes[$index])) { throw "Unexpected changes to node $index" }
    }
    $actual.nodes=@($actual.nodes | Select-Object -Skip 4)
    if ((Encode $actual) -cne $unchanged) { throw 'Template objects or scene metadata changed' }
    Add-Type -AssemblyName System.Drawing
    $roi=@(Select-String -LiteralPath "$out/edit.log" -Pattern '^ActiveROI (\d+) (\d+)$')
    if ($roi.Count -ne 1) { throw 'Missing activation comparison region' }
    $cx=[int]$roi[0].Matches[0].Groups[1].Value
    $cy=[int]$roi[0].Matches[0].Groups[2].Value
    $samples=[ordered]@{}
    foreach ($label in 'initial','game-on','disabled','revealed','isolated','game-off','menu','restored','mixed','enabled','saved','reopen') {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($label -notin 'menu','mixed') {
                # Sample the face, not the empty transform's crosshair or the mesh outline.
                $pixels=foreach ($dx in 2..4) {
                    foreach ($dy in 3..5) { ($bmp.GetPixel($cx+$dx,$cy-$dy).ToArgb() -band 0xffffff).ToString('x6') }
                }
                $samples[$label]=$pixels -join ','
            }
        } finally { $bmp.Dispose() }
    }
    $samples | ConvertTo-Json | Set-Content -LiteralPath "$out/activation.json"
    if ($samples.initial -ceq $samples.disabled) { throw 'Activation did not change the rendered cube' }
    foreach ($label in 'revealed','isolated','game-off','saved','reopen') {
        if ($samples[$label] -cne $samples.disabled) { throw "Inactive cube pixels changed: $label" }
    }
    foreach ($label in 'game-on','restored','enabled') {
        if ($samples[$label] -cne $samples.initial) { throw "Active cube pixels changed: $label" }
    }
    'PASS: activation controls Scene and Game preview pixels, independent of Reveal and isolation'
    if ($Players) {
        $env:LOCALAPPDATA=$oldProfile
        # No parent links or active flags in the oracle. Before the edit the
        # orange cube and Keep exist; only Keep remains at export time.
        $flat=[ordered]@{id=902;name='Tip';mesh='cube';rgb='FF9C63';position=@(2,2,0);scale=@(0.5,0.5,0.5)}
        $source.nodes=@($flat,$keep)+$template
        Copy-Item -Recurse -LiteralPath "$app/assets/models" -Destination "$out/models"
        [IO.File]::WriteAllText("$out/on.scene",(Encode $source))
        & "$Engine/tools/cook-scene.ps1" -Scene "$out/on.scene" -Tint $plan.MainTint -OutFile "$out/on.bemesh"
        $initial=(Get-FileHash -LiteralPath "$out/original.bemesh").Hash
        if ($initial -cne (Get-FileHash -LiteralPath "$out/on.bemesh").Hash) { throw 'Initial disabled child leaked into cook' }
        $source.nodes=@($keep)+$template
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
        $removed=(Get-Item -LiteralPath "$out/original.bemesh").Length-$report.bytes
        if ($removed -ne 12*33*4) { throw "Expected one cube removed, got $removed bytes" }
        "PASS: four artifacts, twelve triangles removed, matching flat BE2 $expected"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
