#requires -Version 7.7
param([string]$Engine="$PSScriptRoot/../..",[string]$Wang=$env:WANG_EXE,[switch]$Live)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$root=[IO.Path]::GetFullPath("$PSScriptRoot/..")
. "$PSScriptRoot/../tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$root/build/particles-$([guid]::NewGuid().ToString('N'))").FullName
"Particle evidence $out"
$previous=$env:LOCALAPPDATA
$priorWang=$env:WANG_EXE
$env:WANG_EXE=$Wang
$env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
function Invoke-Probe([string]$Mode,[string]$Name) {
    $log="$out/$Name.log"
    & "$out/bin/BlackEngine-Editor.exe" $project $Engine $out $Mode | Tee-Object $log
    if ($LASTEXITCODE -or !(Select-String -LiteralPath $log -SimpleMatch "Particles PASS $template")) {throw "UI probe failed: $log"}
}
function Test-LivePixels([string]$Name) {
    $image=[Drawing.Bitmap]::new("$out/$Name.bmp")
    try {
        $image.Save("$out/$Name.png",[Drawing.Imaging.ImageFormat]::Png)
        if ($Name -notin 'world','canvas') { return }
        # Count strongly saturated pixels, not merely a frame hash. Ordinary
        # scene animation alone must not be able to pass the Live test.
        $pink=0; $green=0
        for ($y=0;$y -lt $image.Height;$y+=2) {
            for ($x=0;$x -lt $image.Width;$x+=2) {
                $c=$image.GetPixel($x,$y)
                if ($c.R -gt 190 -and $c.B -gt 190 -and $c.G -lt 85) { $pink++ }
                if ($c.G -gt 190 -and $c.R -lt 85 -and $c.B -lt 85) { $green++ }
            }
        }
        return [ordered]@{width=$image.Width;height=$image.Height;magenta=$pink;green=$green}
    } finally { $image.Dispose() }
}
function Test-Live {
    $template='demo3d'
    $project="$out/临时 Particle Live"
    $id='org.example.fxinspector'
    & "$Engine/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project -ApplicationId $id
    if ($LASTEXITCODE) { throw 'Template creation failed' }
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $file="$project/assets/particles.json"
    $settings=[ordered]@{format='blackengine.particles/1';enabled=$true;canvas=$false;seed=233;count=192
        life=80;interval=12;x=-1500;y=1600;z=0;rgb='FF00FF'}
    [IO.File]::WriteAllText($file,($settings | ConvertTo-Json -Compress))
    $files=@("$project/game.settings.json","$project/player.settings.json","$project/assets/main.scene",
        "$project/assets/game.graph.json","$project/src/gameplay.wang")
    $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
    Invoke-Probe live live
    if ($before -cne ((Get-FileHash -LiteralPath $files).Hash -join ':')) { throw 'Unrelated project changes' }
    $settings.canvas=$true
    $settings.rgb='00FF00'
    $saved=Get-Content -Raw -LiteralPath $file | ConvertFrom-Json -AsHashtable
    foreach ($name in $settings.Keys) {
        if ($saved[$name] -cne $settings[$name]) { throw "Unexpected saved setting: $name" }
    }
    $consumed=& "$Engine/tools/read-particle-settings.ps1" -Project $project
    if (!$consumed.canvas -or $consumed.rgb -ne 0x00ff00) { throw 'Engine rejected the Inspector result' }
    $lines=Get-Content -LiteralPath "$out/live.log"
    $children=@($lines -cmatch '^GPU child=')
    if ($children.Count -ne 2 -or $children[0] -cnotmatch '^GPU child=([1-9][0-9]*) ') { throw 'Missing native child' }
    $playerId=$Matches[1]
    if (!$children[1].StartsWith("GPU child=$playerId ") -or "Inspector Live PASS PID $playerId" -cnotin $lines -or
        @($lines -cmatch '^committed=').Count -ne 2 -or ($lines -cmatch 'code-watch pid=|Keeping last preview')) {
        throw 'Unexpected Live process or commits'
    }
    $path=@($lines -clike 'profile=*')
    if ($path.Count -ne 1 -or $path[0].Substring(8) -cnotmatch ('^'+[regex]::Escape("$Engine\build\graph-preview\")+'[0-9a-f]{32}$')) {
        throw 'Unexpected Live profile'
    }
    $profile=$path[0].Substring(8)
    $journal=Get-Content -LiteralPath "$profile/BlackEngine/Games/$id/logs/player.log"
    foreach ($event in 'wgl-print','bundle-reused value=2') {
        if (!($journal -clike "*pid=$playerId event=$event*")) { throw "No native $event confirmation" }
    }
    $journal | Set-Content -LiteralPath "$out/player.log"
    $world=Test-LivePixels world
    $canvas=Test-LivePixels canvas
    Test-LivePixels demo3d-live-draft
    Test-LivePixels demo3d-live-committed
    [ordered]@{playerId=$playerId;profile=$profile;world=$world;canvas=$canvas} |
        ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$out/pixels.json"
    if ($world.width -ne $canvas.width -or $world.height -ne $canvas.height -or
        $world.magenta -lt $canvas.magenta+15 -or $canvas.green -lt $world.green+15) {
        throw "Missing magenta-to-green GPU change: $out/pixels.json"
    }
    "PASS Particle Live pid=$playerId magenta=$($world.magenta)->$($canvas.magenta) green=$($world.green)->$($canvas.green): $out"
}
Push-Location -LiteralPath $root
try {
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Particles.wang' -OutDir "$out/bin" -Root (Split-Path $PSScriptRoot) -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    Add-Type -AssemblyName System.Drawing
    if ($Live) { Test-Live; return }
    foreach ($template in 'demo3d','demo2d') {
        $project="$out/星海 $template"
        pwsh -NoProfile -File "$Engine/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project
        if ($LASTEXITCODE) {throw 'Template creation failed'}
        [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
        $file="$project/assets/particles.json"
        if ([IO.File]::Exists($file)) {throw 'Test requires a fresh template without particle settings'}
        $files=@("$project/game.settings.json","$project/player.settings.json","$project/assets/main.scene","$project/assets/game.graph.json")
        $before=(Get-FileHash -LiteralPath $files).Hash -join ':'
        Invoke-Probe edit $template
        $consumed=& "$Engine/tools/read-particle-settings.ps1" -Project $project -Sprites:($template -eq 'demo2d')
        if (!$consumed.enabled -or !$consumed.canvas -or $consumed.rgb -ne 0x3dc8ff -or $consumed.seed -ne 2147483646) {
            throw 'Engine did not consume the authored settings'
        }
        $cfg=Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
        if ($cfg.format -cne 'blackengine.particles/1' -or !$cfg.enabled -or !$cfg.canvas -or $cfg.seed -ne 2147483646 -or
            $cfg.rgb -cne '3DC8FF' -or $cfg.x -ne -1600 -or $cfg.count -ne 120) {throw 'Particle readback mismatch'}
        foreach ($name in 'saved','conflict') {
            $bmp=[Drawing.Bitmap]::new("$out/$template-$name.bmp")
            try {
                if ($bmp.Width -lt 1110 -or $bmp.Height -lt 683) {throw 'Undersized UI probe'}
                if ($name -eq 'saved') {
                    $pixels=0
                    for ($x=($bmp.Width-900)/2+22;$x -lt ($bmp.Width-900)/2+288;$x+=2) {
                        for ($y=($bmp.Height-540)/2+106;$y -lt ($bmp.Height-540)/2+360;$y+=2) {
                            if (($bmp.GetPixel($x,$y).ToArgb() -band 0xffffff) -eq 0x3dc8ff){$pixels++}
                        }
                    }
                    if ($pixels -lt 80) {throw "Color swatch not rendered ($pixels)"}
                }
                $bmp.Save("$out/$template-$name.png",[Drawing.Imaging.ImageFormat]::Png)
            } finally {$bmp.Dispose()}
        }
        if ($template -eq 'demo3d') {
            # A hard link to an otherwise valid configuration must not be writable.
            $copy="$out/linked.json"
            New-Item -ItemType HardLink -Path $copy -Target $file | Out-Null
            $hash=(Get-FileHash -LiteralPath $file).Hash
            Invoke-Probe blocked linked
            if ((Get-FileHash -LiteralPath $file).Hash -ne $hash -or (Get-FileHash -LiteralPath $copy).Hash -ne $hash) {throw 'Changed link'}
            Remove-Item -LiteralPath $copy
        } else {
            $valid=[IO.File]::ReadAllText($file)
            [IO.File]::WriteAllText("$out/valid-2d.json",$valid)
            foreach ($case in 'invalid','oversize','bom') {
                $bad=switch ($case) {
                    invalid {$valid.Replace('"canvas":true','"canvas":false')}
                    oversize {$valid.PadRight(4097)}
                    bom {([char]0xfeff).ToString()+$valid}
                }
                [IO.File]::WriteAllText($file,$bad)
                $hash=(Get-FileHash -LiteralPath $file).Hash
                Invoke-Probe blocked $case
                if ((Get-FileHash -LiteralPath $file).Hash -ne $hash) {throw "Rewrote $case"}
            }
            [IO.File]::WriteAllText($file,$valid)
        }
        if ($before -ne ((Get-FileHash -LiteralPath $files).Hash -join ':') -or (Test-Path "$project/build") -or
            (Get-ChildItem -LiteralPath "$project/assets" -Filter 'particles.json.*.tmp')) {throw 'Unexpected write or build'}
    }
    "Verified particle Inspector: $out"
} finally {$env:LOCALAPPDATA=$previous;$env:WANG_EXE=$priorWang;Pop-Location}
