#requires -Version 7.7
# Native input and GPU readback. Never target a resident Editor process.
param([string]$Wang=$env:WANG_EXE,[string]$Engine="$PSScriptRoot/../..",[switch]$Players)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/..").FullName
$Engine=(Get-Item -LiteralPath $Engine).FullName
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$out=[IO.Directory]::CreateDirectory("$root/build/hierarchy-context-$([guid]::NewGuid().ToString('N'))").FullName
$game="$out/层级 QA"
"Hierarchy evidence: $out"
$old=$env:LOCALAPPDATA
$oldWang=$env:WANG_EXE
Push-Location -LiteralPath $root
try {
    $env:WANG_EXE=$Wang
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/profile").FullName
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/HierarchyContext.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset behavior -Project $game
    if ($LASTEXITCODE) { throw 'Disposable project creation failed' }
    $scene="$game/assets/main.scene"
    foreach ($path in $game,"$game/assets",$scene) {
        if ((Get-Item -LiteralPath $path).LinkType) { throw 'Expected plain disposable project' }
    }
    [IO.File]::WriteAllText("$game/.editor-disposable",'hierarchy-context')
    $other=@("$game/assets/game.graph.json","$game/assets/night.scene.json","$game/game.settings.json",
        "$game/blackengine.project.json","$game/player.settings.json","$game/src/main.wang")
    $before=(Get-FileHash -LiteralPath $other).Hash -join ':'
    $initial=Get-Content -Raw -LiteralPath $scene | ConvertFrom-Json
    $saved=''
    foreach ($mode in 'edit','reopen') {
        & "$out/bin/BlackEngine-Editor.exe" $game $Engine $out $mode | Tee-Object -FilePath "$out/$mode.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/$mode.log" -SimpleMatch "Hierarchy HWND PASS $mode")) {
            throw "Native hierarchy $mode failed: $out/$mode.log"
        }
        if (((Get-FileHash -LiteralPath $other).Hash -join ':') -cne $before) { throw 'Unexpected non-scene edit' }
        $hash=(Get-FileHash -LiteralPath $scene).Hash
        if ($mode -eq 'edit') { $saved=$hash }
        elseif ($saved -cne $hash) { throw 'Reopening changed saved scene' }
    }
    $final=Get-Content -Raw -LiteralPath $scene | ConvertFrom-Json
    if (($final.nodes.id | Sort-Object) -join ',' -cne '0,1,2,3,4,5,6') { throw 'Unstable or duplicate IDs' }
    foreach ($node in $initial.nodes) {
        if ($node.id -eq 1) { $node.name='英雄 A' }
        $actual=$final.nodes | Where-Object id -eq $node.id
        if (($node|ConvertTo-Json -Compress) -cne ($actual|ConvertTo-Json -Compress)) {
            throw "Unexpected edit at ID $($node.id)"
        }
    }
    $new=$final.nodes | Where-Object id -gt 3 | Sort-Object id
    if ($new.mesh -join ',' -cne 'cube,plane,pyramid' -or $new.name -join ',' -cne 'Cube,Plane,Pyramid') {
        throw 'Primitive name or mesh mismatch'
    }
    Add-Type -AssemblyName System.Drawing
    foreach ($label in 'before','draft','batch','create','reopen') {
        $bmp=[Drawing.Bitmap]::new("$out/$label.bmp")
        try {
            $bmp.Save("$out/$label.png",[Drawing.Imaging.ImageFormat]::Png)
            if ($label -in 'before','draft') {
                # Sample just the active name cell of row 2, not the Inspector.
                $cell=$bmp.Clone([Drawing.Rectangle]::new(64,190,90,24),$bmp.PixelFormat)
                try { $cell.Save("$out/$label-cell.png",[Drawing.Imaging.ImageFormat]::Png) }
                finally { $cell.Dispose() }
            }
        } finally { $bmp.Dispose() }
    }
    if ((Get-FileHash "$out/before-cell.png").Hash -ceq (Get-FileHash "$out/draft-cell.png").Hash) {
        throw 'No visual change inside the hierarchy name cell'
    }
    "Hierarchy context PASS: protected drafts, context targets, create, stable IDs, save and reopen; $out"
    if ($Players) {
        # The earlier behavior fixture is not a gameplay project. Author a
        # separate playable project on the actual HWND before any packaging.
        $env:LOCALAPPDATA=$old
        $app="$out/Island"
        & "$Engine/tools/templates.ps1" -Action Create -Id demo3d -ScenePreset gameplay -Project $app
        $plan=& "$Engine/tools/project-graph.ps1" -Project $app
        $scene=$plan.MainScene
        $prior=(Get-Content -Raw -LiteralPath $scene | ConvertFrom-Json).nodes
        $graph=(Get-FileHash "$app/assets/game.graph.json").Hash
        & "$Engine/tools/cook-scene.ps1" -Scene $scene -Tint $plan.MainTint -OutFile "$out/original.bemesh"
        [IO.File]::WriteAllText("$app/.editor-disposable",'hierarchy-context')
        $env:LOCALAPPDATA="$out/profile"
        & "$out/bin/BlackEngine-Editor.exe" $app $Engine $out game | Tee-Object -FilePath "$out/game.log"
        if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/game.log" -SimpleMatch 'Hierarchy HWND PASS game')) {
            throw "Gameplay authoring failed: $out/game.log"
        }
        $env:LOCALAPPDATA=$old
        $preview=[Drawing.Bitmap]::new("$out/game-saved.bmp")
        try { $preview.Save("$out/game-saved.png",[Drawing.Imaging.ImageFormat]::Png) }
        finally { $preview.Dispose() }
        $edited=(Get-Content -Raw -LiteralPath $scene|ConvertFrom-Json).nodes
        $extra=@($edited|Where-Object id -NotIn $prior.id)
        if ($edited.Count -ne $prior.Count+3 -or ($extra.mesh -join ',') -cne 'cube,plane,pyramid' -or
            $extra[-1].name -cne '峰顶 QA' -or (Get-FileHash "$app/assets/game.graph.json").Hash -ne $graph) {
            throw 'Saved project did not retain the expected three distinct primitives and graph'
        }
        $report=& "$PSScriptRoot/authored-players.ps1" -Engine $Engine -Project $app -Evidence $out
        # Cube (12), plane (2), pyramid (6). Each BE2 triangle is 33 float32s.
        $growth=$report.bytes-(Get-Item -LiteralPath "$out/original.bemesh").Length
        if ($report.copies -ne 4 -or $report.format -cne 'BE2' -or $growth -ne (12+2+6)*33*4 -or
            $report.sha256 -eq (Get-FileHash "$out/original.bemesh").Hash) {
            throw 'Stale or incomplete package geometry'
        }
        $report|ConvertTo-Json|Set-Content -LiteralPath "$out/players.json"
        "PASS: saved main.scene -> 4 packages; $out/players.json"
    }
} finally {
    Pop-Location
    $env:LOCALAPPDATA=$old
    $env:WANG_EXE=$oldWang
}
