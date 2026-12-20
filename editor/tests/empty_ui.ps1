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
$out=[IO.Directory]::CreateDirectory("$root/build/empty-ui-$([guid]::NewGuid().ToString('N'))").FullName
"Empty transform evidence: $out"
$app="$out/空物体 QA"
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
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/EmptyUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'empty-ui')
    $protected=ProtectedFiles
    $source=ReadScene
    $unchanged=Encode $source
    # The second selected mesh is also the group pivot. After translating
    # the group one unit along X, its children land at (-1,0.5,0) and (2,2,0).
    $a=[ordered]@{id=901;name='Base';mesh='cube';rgb='40DBC4';position=@(-2,0.5,0);scale=@(0.5,0.5,0.5)}
    $b=[ordered]@{id=902;name='Tip';mesh='cube';rgb='FF9C63';position=@(1,2,0);scale=@(0.5,0.5,0.5)}
    $template=$source.nodes
    $source.nodes=@($a,$b)+$template
    [IO.File]::WriteAllText($scene,(Encode $source))
    $original=(Get-FileHash -LiteralPath $scene).Hash
    if ($Players) {
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        & "$Engine/tools/cook-scene.ps1" -Scene $scene -Tint $plan.MainTint -OutFile "$out/original.bemesh"
    }
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out $mode | Tee-Object -FilePath "$out/$mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "Empty HWND PASS $mode")) {
            throw "Native empty probe failed: $out/$mode.log"
        }
        if ((ProtectedFiles) -cne $protected) { throw "Non-scene project change: $mode" }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') {
            if ($hash -ceq $original) { throw 'No edit saved' }
            $saved=$hash
        } elseif ($hash -cne $saved) { throw 'Reopen changed saved scene' }
    }
    $actual=ReadScene
    if (($actual.nodes[0..3].id -join ',') -cne '903,901,902,904' -or
        ($actual.nodes[1..3].parent -join ',') -cne '903,903,903' -or
        $actual.nodes[0].name -cne '组A' -or $actual.nodes[3].name -cne 'GameObject') {
        throw 'Saved empty transform hierarchy mismatch'
    }
    foreach ($node in $actual.nodes[0,3]) {
        if ($node.mesh -cne 'empty') { throw 'Expected an empty transform' }
        foreach ($key in 'rgb','meshIndex','tint','layer','spin') {
            if ($node.Contains($key)) { throw "Unexpected renderer field $key" }
        }
    }
    $actual.nodes=@($actual.nodes | Select-Object -Skip 4)
    if ((Encode $actual) -cne $unchanged) { throw 'Template objects or scene metadata changed' }
    Add-Type -AssemblyName System.Drawing
    $roi=@(Select-String -LiteralPath "$out/edit.log" -Pattern '^MaskROI (\d+) (\d+)$')
    if ($roi.Count -ne 1) { throw 'Missing mask comparison region' }
    $cx=[int]$roi[0].Matches[0].Groups[1].Value
    $cy=[int]$roi[0].Matches[0].Groups[2].Value
    $samples=[ordered]@{}
    foreach ($label in 'root','rename','group','menu','child','moved','isolated','hidden','locked','parent-only','restored','saved','reopen') {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($label -in 'moved','isolated','hidden','locked','parent-only','restored') {
                # Sample the face, not the empty transform's crosshair or the mesh outline.
                $pixels=foreach ($dx in 2..4) {
                    foreach ($dy in 3..5) { ($bmp.GetPixel($cx+$dx,$cy-$dy).ToArgb() -band 0xffffff).ToString('x6') }
                }
                $samples[$label]=$pixels -join ','
            }
        } finally { $bmp.Dispose() }
    }
    $samples | ConvertTo-Json | Set-Content -LiteralPath "$out/visibility.json"
    if ($samples.hidden -ceq $samples.moved) { throw 'Hidden branch still renders the cube' }
    foreach ($label in 'isolated','locked','parent-only','restored') {
        if ($samples[$label] -cne $samples.moved) { throw "Unexpected cube pixels: $label" }
    }
    'PASS: cube pixels hidden with H, preserved by isolation, picking lock, Alt parent-only clicks and restoration'
    'PASS: root, parent, child, rename, transforms, GPU pick-through, history and reopen'
    if ($Players) {
        $env:LOCALAPPDATA=$oldProfile
        # Explicit world positions. Neither grouping object exists in this input.
        $a.position=@(-1,0.5,0);$b.position=@(2,2,0)
        $source.nodes=@($a,$b)+$template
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
        if ($growth -ne 0 -or $expected -ceq (Get-FileHash -LiteralPath "$out/original.bemesh").Hash) {
            throw "Expected changed positions but no additional BE2 geometry, got $growth extra bytes"
        }
        "PASS: four artifacts, no extra geometry, parent-free BE2 reference $expected"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
