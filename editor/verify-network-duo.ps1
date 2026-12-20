#requires -Version 7.7
# Only fresh projects and accounts. Never attach to an existing listener.
param([switch]$Sprites,[ValidateSet('frame','state')][string]$Mode='frame',
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl',
      [switch]$Restart,[switch]$UIOnly,[switch]$LongHold,[switch]$Particles,[switch]$Aspects,
      [string]$Engine="$PSScriptRoot/..",[string]$Wang=$env:WANG_EXE)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/../tools/resolve-gui.ps1"
$guiRoot=Get-BeGuiRoot
$Mode=$Mode.ToLowerInvariant()
$api=$GraphicsBackend.ToLowerInvariant()
if ($Mode -eq 'state' -and $Sprites) {throw 'State sync requires the 3D gameplay project'}
if ($UIOnly -and ($LongHold -or $Particles -or $Aspects)) {throw 'LongHold, Particles and Aspects require a running game'}
. "$PSScriptRoot/tools/resolve-compiler.ps1"
$Wang=Resolve-EditorCompiler $Wang
$Engine=(Get-Item -LiteralPath $Engine).FullName
$out=[IO.Directory]::CreateDirectory("$PSScriptRoot/build/network-$([guid]::NewGuid().ToString('N'))").FullName
"Evidence: $out"
$project="$out/双开 QA"
$old=$env:WANG_EXE
$prev=$env:LOCALAPPDATA

function Read-Client([string]$Seat,[string]$Client) {
    $dir="$profiles/$Seat"
    if ([IO.File]::Exists("$dir/player.json") -or [IO.File]::Exists("$dir/state.bin")) {throw "Saved data in $Seat"}
    $lines=Get-Content -LiteralPath "$dir/BlackEngine/Games/$app/logs/player.log" | Where-Object {$_ -match " pid=$Client event="}
    if (!($lines -match " event=$api value=0") -or !($lines -match ' event=sync-ready ')) {throw "$Seat missing $api or sync-ready"}
    $map=@{}
    $holds=[ordered]@{}
    $effects=@{}
    $last=0
    foreach ($line in $lines) {
        if ($line -match " event=sync-$Mode value=(\d+) renderer=(.+)$") {
            $tick=[int]$Matches[1]
            $detail=$Matches[2]
            if ($tick -le $last -or $tick-$last -gt 30 -or $detail -notmatch '^p1=\d+ p2=\d+ phase=(\d+) pose=[a-fA-F0-9]{8} x=[-0-9.]+ z=[-0-9.]+$') {throw "Invalid or missing tick: $line"}
            if ([int]$Matches[1] -ne ($tick % 360)) {throw "Incorrect game phase: $line"}
            $last=$tick
            $map[$tick]=$detail
        } elseif ($line -cmatch ' event=sync-hold value=(\d+) renderer=pose=([A-F0-9]{8})$') {
            $key=$Matches[1]
            $pose=$Matches[2]
            if ($holds.Contains($key) -or [int]$key -lt $last) {throw "Regressed or repeated hold: $line"}
            if ($map.ContainsKey([int]$key) -and !$map[[int]$key].Contains("pose=$pose ")) {throw "Pose changed while held: $line"}
            $holds[$key]=$pose
        } elseif ($line -cmatch ' event=sync-vfx value=(\d+) renderer=vfx=(\d+) hash=(\d+)$') {
            $tick=[int]$Matches[1]
            if ($tick -ne [int]$Matches[2] -or $effects.ContainsKey($tick) -or !$map.ContainsKey($tick)) {
                throw "Incorrect VFX clock: $line"
            }
            $effects[$tick]=$Matches[3]
        } elseif ($line -match ' event=sync-(frame|state|hold|vfx) ') {
            throw "Unexpected network event: $line"
        }
    }
    if (!$map.ContainsKey(1)) {throw "Missing first $Mode tick in $Seat"}
    if ($Particles -and $effects.Count -ne $map.Count) {throw "Missing VFX samples for $Seat"}
    return @{frames=$map;holds=$holds;effects=$effects}
}

function Save-Png([string]$Name,[switch]$Game,[switch]$Measure) {
    $bmp=[Drawing.Bitmap]::new("$out/$Name.bmp")
    try {
        if ($Game) {
            $colors=[Collections.Generic.HashSet[int]]::new()
            for ($y=4;$y -lt $bmp.Height;$y+=3) {
                for ($x=4;$x -lt $bmp.Width;$x+=3) { [void]$colors.Add($bmp.GetPixel($x,$y).ToArgb() -band 0xffffff) }
            }
            if ($colors.Count -lt 24) {throw "No usable pixels in $Name"}
        }
        $bmp.Save("$out/$Name.png",[Drawing.Imaging.ImageFormat]::Png)
        if ($Measure) { $bmp.Width; $bmp.Height }
    } finally {$bmp.Dispose()}
}
Push-Location $PSScriptRoot
try {
    $env:WANG_EXE=$Wang
    $env:LOCALAPPDATA=[IO.Directory]::CreateDirectory("$out/local").FullName
    if (!$UIOnly -and ([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains 17841)) {
        throw 'Port 17841 is already in use. No services changed.'
    }
    $id=$Sprites ? 'demo2d' : 'demo3d'
    & "$Engine/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
    if ($LASTEXITCODE) {throw 'Cannot create disposable project'}
    [IO.File]::WriteAllText("$project/.editor-disposable",'yes')
    $app=(Get-Content -LiteralPath "$project/player.settings.json" -Raw|ConvertFrom-Json).applicationId
    $profiles="$env:LOCALAPPDATA/BlackEngine/EditorPlayers/$app"
    $paths=@("$project/player.settings.json","$project/game.settings.json","$project/assets/main.scene","$project/src/gameplay.wang")
    if ($Particles) {
        $paths+="$project/assets/particles.json"
        [ordered]@{
            format='blackengine.particles/1';enabled=$true;canvas=[bool]$Sprites
            seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'
        } | ConvertTo-Json -Compress | Set-Content -LiteralPath $paths[-1] -Encoding utf8NoBOM
    }
    $before=(Get-FileHash -LiteralPath $paths).Hash -join ':'
    Invoke-BeBuildBin -Wang $Wang -Entry 'tests/Duo.wang' -OutDir "$out/bin" -Root $PSScriptRoot -ExtraArgs @('--backend','native','--no-plugins') -TimeoutSeconds 300
    Copy-Item -Recurse -LiteralPath "$guiRoot/fonts/private" -Destination "$out/bin/fonts"
    $argv=@($project,$Engine,$out,$api,($UIOnly ? 'ui' : $Mode))
    $option=''
    if ($Restart) {$option+='restart'}
    if ($LongHold) {$option+='long'}
    if ($Aspects) {$option+='aspects'}
    if ($option) {$argv+=$option}
    & "$out/bin/BlackEngine-Editor.exe" @argv | Tee-Object -FilePath "$out/session.log"
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$out/session.log" -SimpleMatch 'Network Duo PASS')) {throw 'Native network probe failed'}
    if ($before -cne ((Get-FileHash -LiteralPath $paths).Hash -join ':')) {throw 'Project inputs changed'}
    Save-Png network-menu
    if ($UIOnly) {
        if ((Test-Path "$project/build") -or (Test-Path $profiles)) {throw 'Unexpected player build or startup'}
        return
    }
    Save-Png network-confirm
    $rooms=@{}
    $reports=@()
    $round=0
    foreach ($line in Get-Content -LiteralPath "$out/session.log") {
        if ($line -notmatch "^Network $Mode ([a-f0-9]{32}) (\d+) (\d+)$") {continue}
        $room=$Matches[1]; $p1=$Matches[2]; $p2=$Matches[3]
        if ($rooms[$room] -or $p1 -eq $p2) {throw 'Reused room or client'}
        $rooms[$room]=$true
        $left=Read-Client p1 $p1
        $right=Read-Client p2 $p2
        $a=$left.frames
        $b=$right.frames
        $ticks=@($a.Keys | Sort-Object)
        if ($ticks.Count -ne $b.Count) {throw 'One client stopped before the final tick'}
        if ($ticks.Count -lt 4 -or $ticks[-1] -lt 30) {throw "Too few synchronized ticks: $ticks"}
        $samples=foreach ($tick in $ticks) {
            if ($a[$tick] -cne $b[$tick]) {throw "Different client state at $tick : $($a[$tick]) vs $($b[$tick])"}
            if ($Particles -and $left.effects[$tick] -cne $right.effects[$tick]) {throw "Different VFX state at $tick"}
            $a[$tick]
        }
        if (!($samples -match '^p1=4 ')) {throw 'P1 movement not observed'}
        if ($Mode -eq 'frame' -and !($samples -match ' p2=2 ')) {throw 'P2 movement not observed'}
        if ($Mode -eq 'state' -and ($samples -match ' p2=[1-9]')) {throw 'Mirror contributed input'}
        $marker=@(Select-String -LiteralPath "$out/session.log" -Pattern "^Held $room (\d+) (\d+) (\d+) (\d+)$")
        if ($marker.Count -ne 1) {throw 'Missing or duplicate transport result'}
        $pause,$runningStep,$finalTick,$milliseconds=$marker[0].Matches[0].Groups[1..4].Value -as [int[]]
        if ($LongHold -and !$round -and $milliseconds -lt 32000) {throw 'Long pause did not cover the inactivity deadline'}
        $expected=@($pause,($pause+1),($pause+2),($pause+3),($pause+4),($runningStep-1),$runningStep,$finalTick)
        if ($runningStep -lt $pause+6 -or $finalTick -le $runningStep -or $ticks[-1] -gt $finalTick) {throw 'Unexpected tick progression'}
        foreach ($client in $left,$right) {
            if (($client.holds.Keys -join ',') -cne ($expected -join ',')) {throw "Unexpected holds: $($client.holds.Keys -join ',')"}
            foreach ($step in ($pause+1)..($pause+4)+@($runningStep)) {
                if (!$client.frames.ContainsKey($step)) {throw "Missing step sample: $step"}
            }
        }
        foreach ($t in $left.holds.Keys) {
            if ($left.holds[$t] -cne $right.holds[$t]) {throw "Different held poses at tick $t"}
        }
        # Validate the debugger's actual HWND results, including repeated
        # queries before/after the soak. The journal is sampled, so compare
        # effect hashes whenever the held tick also has a sync-vfx record.
        $diagnostics=[ordered]@{}
        foreach ($entry in Select-String -LiteralPath "$out/session.log" -Pattern "^Digest $room (\d+) (\d+) (\d+)$") {
            $key,$rawPose,$rawFx=$entry.Matches[0].Groups[1..3].Value
            $pose=([uint32]([long]$rawPose-1)).ToString('X8')
            if ($left.holds[$key] -cne $pose) {throw "Held pose disagrees with player journals at tick $key"}
            $fx=[long]$rawFx-2
            if ($Particles) {
                if ($fx -lt 0) {throw "Missing VFX digest at held tick $key"}
                foreach ($client in $left,$right) {
                    if ($client.effects.ContainsKey([int]$key) -and $fx -ne [long]$client.effects[[int]$key]) {
                        throw "Held VFX digest disagrees with player journal at tick $key"
                    }
                }
            } elseif ($fx -ne -1) {throw "Expected no VFX at held tick $key"}
            if ($diagnostics.Contains($key) -and $diagnostics[$key].fx -ne $fx) {throw "VFX advanced during hold $key"}
            $diagnostics[$key]=[ordered]@{pose=$pose;fx=$fx}
        }
        foreach ($sampleTick in $pause,($pause+1),($pause+4),$runningStep,$finalTick) {
            if (!$diagnostics.Contains([string]$sampleTick)) {throw "Missing HWND diagnostics at $sampleTick"}
        }
        if ($Particles -and !$left.effects.ContainsKey($pause+1)) {throw 'No VFX oracle for first held step'}
        if ($a[($pause+1)] -notmatch '^p1=8 ' -or $a[($pause+2)] -notmatch '^p1=0 ') {
            throw 'Held key was not consumed exactly once'
        }
        $images=[ordered]@{}
        $aspectHolds=[ordered]@{}
        if ($Aspects) {
            # Every resize must leave the same room, child processes and
            # confirmed pose on the original barrier or its single next step.
            $stages='landscape','mixed','tall','swapped','singlewide','free','stacked','sidebyside'
            $events=@(Select-String -LiteralPath "$out/session.log" -Pattern "^AspectHold $room ")
            if ($events.Count -ne $stages.Count) {throw "Incomplete linked aspect sequence in round $round"}
            for ($i=0;$i -lt $stages.Count;$i++) {
                $stage=$stages[$i]
                $heldTick=$i -lt 2 ? $pause : ($pause+1)
                if ($events[$i].Line -cne "AspectHold $room $stage $heldTick $p1 $p2") {
                    throw "Wrong resize barrier or player identity: $($events[$i].Line)"
                }
                $aspectHolds[$stage]=[ordered]@{tick=$heldTick;digest=$diagnostics[[string]$heldTick]}
            }
            foreach ($phase in 'mixed','mixed-step') { Save-Png "r$round-$phase-workspace" }
        }
        foreach ($seat in 'p1','p2') {
            $frames=[ordered]@{}
            foreach ($phase in 'start','moved','paused','held','step','step-held') {
                Save-Png "r$round-$phase-$seat" -Game
                $frames[$phase]=(Get-FileHash "$out/r$round-$phase-$seat.png").Hash
            }
            if ($frames.paused -ne $frames.held -or $frames.step -ne $frames['step-held']) {throw "GPU changed during hold: $seat"}
            if ($frames.paused -eq $frames.step) {throw "Single step had no visible movement: $seat"}
            if ($Aspects) {
                # Different aspect ratios are intentionally NOT pixel-equal.
                # Compare each player's own frames across exactly one step.
                $rw,$rh=if ($seat -eq 'p1') {16,9} else {9,16}
                $oldSize=''
                foreach ($phase in 'mixed','mixed-step') {
                    $name="r$round-$phase-$seat"
                    $w,$h=Save-Png $name -Game -Measure
                    if ([Math]::Abs($w*$rh-$h*$rw) -gt 8) {throw "Incorrect aspect for $name ($w x $h)"}
                    if ($oldSize -and $oldSize -ne "$w x $h") {throw "Step resized $seat"}
                    $oldSize="$w x $h"
                    $frames[$phase]=(Get-FileHash -LiteralPath "$out/$name.png").Hash
                }
                if ($frames.mixed -eq $frames['mixed-step']) {throw "Mixed-aspect step did not move $seat"}
            }
            $images[$seat]=$frames
            if ($frames.start -eq $frames.moved) {throw "Still $seat"}
        }
        # These fixtures share the camera, render backend and viewport size.
        # Compare only at confirmed barriers, never during free-running draws.
        foreach ($phase in 'paused','step') {
            if ($images.p1[$phase] -cne $images.p2[$phase]) {throw "Different seat pixels at $phase in round $round"}
        }
        foreach ($phase in 'moved','paused','step') { Save-Png "r$round-$phase-workspace" }
        $reports+=[ordered]@{mode=$Mode;backend=$api;template=$id;room=$room;p1=$p1;p2=$p2;ticks=$ticks;matchingSamples=$samples
            heldPoses=$left.holds;heldDiagnostics=$diagnostics;holdMs=$milliseconds;images=$images;vfxSamples=$left.effects.Count
            aspectHolds=$aspectHolds}
        $round++
    }
    if ($round -ne ($Restart ? 2 : 1)) {throw 'Missing network session'}
    if (Get-Process Game -ErrorAction Ignore | Where-Object Path -eq "$project\build\player\Game.exe") {throw 'Orphan client'}
    $reports|ConvertTo-Json -Depth 6|Set-Content "$out/report.json"
    "PASS $Mode $api $id sessions=$round"
} finally {
    Pop-Location
    $env:WANG_EXE=$old
    $env:LOCALAPPDATA=$prev
}
