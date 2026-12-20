#requires -Version 7.7
# Each run uses a fresh native process, profile, and disposable gameplay project.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Players,[switch]$Sprites)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
if ($Sprites -and $Players) { throw 'The 2D hierarchy is tools-only: use -Sprites separately from -Players.' }
$template=if ($Sprites) {'demo2d'} else {'demo3d'}
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/row-edit-$([guid]::NewGuid().ToString('N'))").FullName
"Row editing evidence: $out"
$app="$out/层级 QA"
$scene="$app/assets/main.scene"
$oldProfile=$env:LOCALAPPDATA
$oldWang=$env:WANG_EXE
function ProtectedFiles {
    # Also detect new, deleted and renamed files, not just edits to known inputs.
    (Get-ChildItem -File -Force -Recurse -LiteralPath $app | Sort-Object FullName | ForEach-Object {
        if ($_.LinkType) { throw 'Unexpected link in fixture' }
        if ($_.FullName -ne [IO.Path]::GetFullPath($scene)) {
            $_.FullName+':'+(Get-FileHash -LiteralPath $_.FullName).Hash
        }
    }) -join [Environment]::NewLine
}
function ConfirmScene($Source,$Result) {
    $order=if ($Sprites) { @(0,2,1,4,3) } else { @(0,10,47,48,12,9,11)+@($Source.nodes.id | Select-Object -Skip 5) }
    if (($Result.nodes.id -join ',') -cne ($order -join ',')) { throw 'Unexpected final document order or IDs' }
    $expected=foreach ($id in $order) {
        $oldId=if ($Sprites -and $id -eq 4) { 2 } else { switch ($id) { 47 { 9 } 48 { 11 } default { $id } } }
        $row=$Source.nodes | Where-Object id -eq $oldId
        # Make a new instance so renaming ID 9 cannot contaminate its copy.
        $node=$row | ConvertTo-Json -Depth 16 | ConvertFrom-Json
        $node.id=$id
        if ($id -eq 9) { $node.name='峰' }
        if ($id -ne $oldId) { $node.name+=' (1)' }
        $node
    }
    $Source.nodes=$expected
    if (($Source | ConvertTo-Json -Depth 16 -Compress) -cne ($Result | ConvertTo-Json -Depth 16 -Compress)) {
        throw 'Moved node, copied source snapshot or unrelated scene properties were modified'
    }
}
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/RowEditUi.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $app
    if ($LASTEXITCODE) { throw 'Cannot create disposable gameplay project' }
    foreach ($path in $app,"$app/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected a plain disposable project' }
    }
    [IO.File]::WriteAllText("$app/.editor-disposable",'row-edit-ui')
    $atlases=@("$app/assets/sprites.png","$app/assets/sprites-night.png")
    if ($Sprites) { $atlasFiles=(Get-FileHash -LiteralPath $atlases).Hash -join ':' }
    $protected=ProtectedFiles
    $initial=Get-Content -LiteralPath $scene -Raw | ConvertFrom-Json
    $original=(Get-FileHash -LiteralPath $scene).Hash
    if ($Players) {
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        & "$Engine/tools/cook-scene.ps1" -Scene $scene -Tint $plan.MainTint -OutFile "$out/original.bemesh"
    }
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out $mode | Tee-Object -FilePath "$out/$mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "Row HWND PASS $mode")) {
            throw "Native row editing probe failed: $out/$mode.log"
        }
        if ((ProtectedFiles) -cne $protected) { throw "Non-scene project change: $mode" }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') {
            if ($hash -ceq $original) { throw 'No edit saved' }
            $saved=$hash
        } elseif ($hash -cne $saved) { throw 'Reopen changed saved scene' }
    }
    ConfirmScene $initial (Get-Content -LiteralPath $scene -Raw | ConvertFrom-Json)
    Add-Type -AssemblyName System.Drawing
    $samples=[ordered]@{}
    $line=286
    if ($Sprites) {
        if (((Get-FileHash -LiteralPath $atlases).Hash -join ':') -cne $atlasFiles) { throw '2D atlas changed on disk' }
        $line=190
        $bounds=@(Select-String -LiteralPath "$out/edit.log","$out/reopen.log" -Pattern '^Atlas (\d+) (\d+) (\d+)$')
        if ($bounds.Count -ne 2 -or $bounds[0].Line -cne $bounds[1].Line) { throw 'Missing or changed atlas bounds' }
        $b=$bounds[0].Matches[0].Groups
        $roi=[Drawing.Rectangle]::new([int]$b[1].Value,[int]$b[2].Value,[int]$b[3].Value,[int]$b[3].Value)
        $atlasPixels=[ordered]@{}
    }
    foreach ($label in 'before','insertion','escaped','moved','saved','reopen') {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            # Span inside the 194px minimum width, away from control gutters.
            # Gap 5 in the 3D fixture, gap 1 in the 2D tools-only fixture.
            $hits=0
            foreach ($y in ($line-1),$line) {
                for ($x=64;$x -lt 164;$x++) {
                    if (($bmp.GetPixel($x,$y).ToArgb() -band 0xffffff) -eq 0x69b9ff) { $hits++ }
                }
            }
            $samples[$label]=$hits
            if ($Sprites) {
                $tile=$bmp.Clone($roi,$bmp.PixelFormat)
                $stream=[IO.MemoryStream]::new()
                try {
                    $tile.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
                    $atlasPixels[$label]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream.ToArray()))
                } finally { $stream.Dispose();$tile.Dispose() }
            }
        } finally { $bmp.Dispose() }
    }
    if ($Sprites) {
        $atlasPixels | ConvertTo-Json | Set-Content -LiteralPath "$out/atlas.json"
        if (@($atlasPixels.Values | Sort-Object -Unique).Count -ne 1) { throw 'Tool node edits changed atlas pixels' }
        'PASS: both sprite atlases unchanged on disk, six matching GPU atlas regions'
    }
    $samples | ConvertTo-Json | Set-Content -LiteralPath "$out/line.json"
    foreach ($key in $samples.Keys) {
        $expected=if ($key -eq 'insertion') {200} else {0}
        if ($samples[$key] -ne $expected) { throw "Insertion line pixel mismatch: $key ($($samples[$key]))" }
    }
    "PASS: 200 insertion pixels, no residual marker, saved order and snapshots, protected files and fresh process."
    if ($Players) {
        $env:LOCALAPPDATA=$oldProfile
        $report=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $app -Evidence $out
        # Pasting two cubes adds 24 BE2 triangles of 33 float32s.
        $growth=$report.bytes-(Get-Item -LiteralPath "$out/original.bemesh").Length
        if ($report.copies -ne 4 -or $report.format -cne 'BE2' -or $growth -ne 24*33*4 -or
            $report.sha256 -eq (Get-FileHash "$out/original.bemesh").Hash) { throw 'Wrong player geometry' }
        if ((ProtectedFiles) -cne $protected -or (Get-FileHash -LiteralPath $scene).Hash -cne $saved) {
            throw 'Packaging modified the source project'
        }
        $report|ConvertTo-Json|Set-Content -LiteralPath "$out/players.json"
        "PASS: scene edits in four player artifacts, BE2 growth $growth bytes"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$oldProfile
    $env:WANG_EXE=$oldWang
}
