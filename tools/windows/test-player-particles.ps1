#requires -Version 7.5
# Exercise the shipping player, not a shader fixture. No installation, focus
# change or global key events: --verify drives the player's own hidden HWND.
param([ValidateSet('d3d12','wgl')][string]$GraphicsBackend='d3d12',[switch]$Sprites,[switch]$Disabled)
$ErrorActionPreference='Stop'
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Windows x64 hardware player required' }
. "$PSScriptRoot/renderer-probe.ps1"
. "$PSScriptRoot/read-frame.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
$run=[IO.Directory]::CreateDirectory("$root/build/player-particles/$([guid]::NewGuid().ToString('N'))").FullName
$project="$run/game"
$template=$Sprites ? 'demo2d' : 'demo3d'
$clock=$Sprites ? 'tick' : 'phase'
$ticks=8,32,56 # one burst, overlap, expiration + subsequent burst
# Independent VFX1 integer fixture at 0,8,...,56. Fold all submitted bursts
# (ticks 1/25/49), seed, capacity, tick, active count, then only live bursts.
$expectedHashes=614020720,2065112692,434063869,950498693,1725715469,690524203,1802816584,1977179764
$frameWidth,$frameHeight=960,540
$game=$true
$baseline=@{}
$world=@{}
Write-Host "Particle evidence=$run"

function Test-ShaderBundle([string]$exe,[bool]$enabled) {
    # Read-only PE inspection: disabled players must not just skip drawing.
    $binary=[Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes($exe))
    if ($binary.Contains('VFX tick=') -ne $enabled) { throw 'Unexpected compiled VFX diagnostics' }
    $pe=[System.Reflection.PortableExecutable.PEReader]::new([IO.File]::OpenRead($exe))
    try {
        $table=$pe.PEHeaders.PEHeader.ResourceTableDirectory
        $data=$pe.GetSectionData($table.RelativeVirtualAddress).GetReader(0,$table.Size).ReadBytes($table.Size)
        $reader=[BitConverter]
        $pos=0
        foreach ($level in 'type','id') {
            $n=[int]$reader::ToUInt16($data,$pos+12)+$reader::ToUInt16($data,$pos+14)
            $entries=@{}
            for ($i=0;$i -lt $n;$i++) {
                $offset=$pos+16+8*$i
                $entries[$reader::ToInt32($data,$offset)]=$reader::ToInt32($data,$offset+4)
            }
            if ($level -eq 'type') {
                if (!$entries.ContainsKey(10) -or $entries[10] -ge 0) { throw 'Missing RCDATA directory' }
                $pos=$entries[10] -band 0x7fffffff
            }
        }
        foreach ($id in 305..308) {
            $expected=$GraphicsBackend -eq 'd3d12' -and ($id -le 306 -or $enabled)
            if ($entries.ContainsKey($id) -ne $expected) { throw "Unexpected shader bundle for RCDATA/$id" }
        }
    } finally { $pe.Dispose() }
}

function Compare-Rgb([byte[]]$original,[byte[]]$current,[bool]$checkAnchor) {
    # GPU readback is bottom-up BGRA. Check every pixel, excluding alpha.
    # Source-over can move each channel only towards the configured FFB84D.
    $tint=77,184,255
    $changed=$peak=0
    for ($i=0;$i -lt $current.Length;$i+=4) {
        if ($original[$i] -eq $current[$i] -and $original[$i+1] -eq $current[$i+1] -and $original[$i+2] -eq $current[$i+2]) { continue }
        # At tick 8 the age is 7: |vx|<=80, vy=50..169, gravity 2.
        # The emitter starts 100 px above center, radius <=6 px.
        if ($checkAnchor) {
            $x=($i/4)%$frameWidth
            $y=$frameHeight-1-[Math]::Floor($i/(4*$frameWidth))
            # centerY = 270 - (1000 + 7*vy - 2*7*8)/10 = 62.9..146.2
            if ([Math]::Abs($x-480) -gt 63 -or $y -lt 56 -or $y -gt 154) {
                throw "Canvas burst escaped its projected envelope at $x,$y"
            }
        }
        $delta=0
        for ($c=0;$c -lt 3;$c++) {
            $a=[int]$original[$i+$c]
            $b=[int]$current[$i+$c]
            if ($b -lt [Math]::Min($a,$tint[$c])-2 -or $b -gt [Math]::Max($a,$tint[$c])+2) {
                throw "Unexpected RGB change outside particle tint range at byte $($i+$c)"
            }
            $delta=[Math]::Max($delta,[Math]::Abs($a-$b))
        }
        if ($delta -gt 4) { ++$changed }
        $peak=[Math]::Max($peak,$delta)
    }
    if ($changed -lt 24 -or $changed -gt $original.Length/40 -or $peak -lt 32) {
        throw "Expected a visible localized effect; changed=$changed peak=$peak"
    }
    [ordered]@{changedRgbOver4=$changed;peak=$peak}
}

# Use the same isolated account for two cold restores. The Session persists
# its clock; the emitter is not a save field and must never replay past bursts.
function Test-SpriteResume([int]$revision) {
    $from=56+8*($revision-1)
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    try {
        $initial=Read-Frame "resume$revision" 0 -Png
        if ($revision -eq 1 -and $initial -cne $baseline.samples[56].sha256) {
            throw 'Cold restore should match the control image without effects at gameplay tick 56'
        }
        if ((Read-Frame "focus$revision" 65) -cne $initial) { throw 'Restore focus advanced the game' }
        $null=Read-Frame "advance$revision" -ElapsedNs 133333334 -Png
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(5000) -or $proc.ExitCode) { throw 'Sprite profile did not save cleanly' }
        $playerLog=$trace.GetAwaiter().GetResult()
        $null=Get-PlayerRenderer $playerLog $GraphicsBackend
        Get-GameTrace 0
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $trace.GetAwaiter().GetResult() | Set-Content "$dir/resume$revision.txt"
        $proc.Dispose()
    }
    $fx=@(($playerLog -split '\r?\n') -cmatch '^VFX ')
    if ($fx.Count -ne 3) { throw 'Missing sprite profile particle trace' }
    for ($i=0;$i -lt 3;$i++) {
        $elapsed=$i -eq 2 ? 8 : 0
        $active=$elapsed ? 48 : 0
        $hash=$expectedHashes[$elapsed/8]
        if ($metrics[$i].state.tick -ne $from+$elapsed -or
            $fx[$i] -cne "VFX tick=$elapsed active=$active canvas=1 hash=$hash") {
            throw "Wrong gameplay / particle clocks after revision $revision"
        }
        $metrics[$i].vfx=[ordered]@{tick=$elapsed;active=$active;hash=$hash}
    }
    $saved=Get-Content -Raw -LiteralPath "$profiles/$app/p1/player.json" | ConvertFrom-Json
    if ($saved.applicationId -cne $app -or $saved.playerId -cne 'p1' -or $saved.pid -ne 0 -or
        $saved.revision -ne $revision+1) { throw 'Wrong profile revision after sprite restore' }
    [ordered]@{restored=$revision;saved=$saved.revision;frames=$metrics}
}

function Test-Player([string]$dir,[string]$mode) {
    $exe="$dir/windows/BlackEnginePlayer.exe"
    Test-ShaderBundle $exe ($mode -ne 'off')
    $msi=@(Get-ChildItem -LiteralPath "$dir/windows" -File -Filter '*.msi')
    if ($msi.Count -ne 1) { throw 'Expected one Windows MSI' }
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $samples=@{}
    $start=[Diagnostics.ProcessStartInfo]::new($exe)
    $start.ArgumentList.Add('--verify')
    if ($Sprites -and $mode -eq 'canvas') {
        $profiles=[IO.Directory]::CreateDirectory("$dir/accounts").FullName
        $app=(Get-Content -Raw -LiteralPath "$project/player.settings.json" | ConvertFrom-Json).applicationId
        foreach ($arg in '--player-id','p1','--profile-root',$profiles) { $start.ArgumentList.Add($arg) }
    }
    $start.UseShellExecute=$false
    $start.WorkingDirectory=$dir
    $start.CreateNoWindow=$true
    $start.WindowStyle='Hidden'
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$dir/profile").FullName
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    try {
        $zero=Read-Frame initial 0 -Png
        if ((Read-Frame focus 65) -cne $zero) { throw 'Initial tick advanced on focus' }
        foreach ($pass in 'tick','replay') {
            for ($t=8;$t -le $ticks[-1];$t+=8) {
                $sha=Read-Frame "$pass$t" -ElapsedNs 133333334 -Png:($pass -eq 'tick' -and $t -in $ticks)
                if ($pass -eq 'tick') {
                    $samples[$t]=[ordered]@{sha256=$sha}
                    if ($t -in $ticks) { $samples[$t].pixels=$frame.Clone() }
                } elseif ($sha -cne $samples[$t].sha256) { throw "$mode non-deterministic GPU replay at $t" }
            }
            if ($pass -eq 'tick') {
                $null=Read-Frame blur 70
                if ((Read-Frame paused -ElapsedNs 4000000000) -cne $sha) { throw "$mode advanced while unfocused" }
                $null=Read-Frame refocus 65
                $null=Read-Frame down -VirtualKey 82 -Press
                $null=Read-Frame up -VirtualKey 82
                if ((Read-Frame reset -ElapsedNs 16666667) -cne $zero) { throw "$mode did not reset on R" }
            }
        }
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(5000) -or $proc.ExitCode) { throw 'Native particle player failed to exit' }
        $playerLog=$trace.GetAwaiter().GetResult()
        $renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
        Get-GameTrace 0
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $trace.GetAwaiter().GetResult() | Set-Content "$dir/renderer.txt"
        $proc.Dispose()
    }
    $events=[regex]::Matches($playerLog,'(?m)^VFX tick=(\d+) active=(\d+) canvas=([01]) hash=(\d+)\r?$')
    $expected=$mode -eq 'off' ? 0 : $metrics.Count
    if ($events.Count -ne $expected -or [regex]::Matches($playerLog,'(?m)^VFX ').Count -ne $expected) {
        throw "Unexpected number of $mode particle frames: $($events.Count) expected $expected"
    }
    if ($states.initial[$clock] -ne 0 -or $states.reset[$clock] -ne 0 -or
        $states.paused.ticks -ne 0 -or $states.paused[$clock] -ne $ticks[-1]) { throw 'Invalid pause/reset state' }
    for ($t=8;$t -le $ticks[-1];$t+=8) {
        if ($states["tick$t"][$clock] -ne $t -or $states["replay$t"][$clock] -ne $t) {
            throw "Incorrect Wang game time at $t"
        }
    }
    $hashes=@{}
    for ($i=0;$i -lt $events.Count;$i++) {
        $g=$events[$i].Groups
        $tick=[int]$g[1].Value
        $active=[int]$g[2].Value
        $hash=$g[4].Value
        $alive=if (!$tick) { 0 } elseif ($tick -le 24) { 48 } else { 96 }
        if ($tick -ne $metrics[$i].state[$clock] -or $active -ne $alive -or
            [int]$g[3].Value -ne [int]($mode -eq 'canvas')) { throw "Unexpected $mode VFX: $($events[$i].Value)" }
        if ($tick%8 -or $tick -gt 56 -or [long]$hash -ne $expectedHashes[$tick/8]) {
            throw "VFX1 simulation/replay mismatch at $tick (hash $hash)"
        }
        $hashes[$tick]=$hash
        $metrics[$i].vfx=[ordered]@{tick=$tick;active=$active;hash=$hash}
    }
    $diff=[ordered]@{}
    if ($mode -eq 'off') {
        $baseline.zero=$zero
        $baseline.samples=$samples
        $baseline.states=$metrics.state | ConvertTo-Json -Compress
    } else {
        if ($baseline.zero -cne $zero -or $baseline.states -cne ($metrics.state | ConvertTo-Json -Compress)) {
            throw 'Enabling particles changed the initial image or the Wang gameplay trace'
        }
        foreach ($t in $ticks) {
            $diff["tick$t"]=Compare-Rgb $baseline.samples[$t].pixels $samples[$t].pixels ($t -eq 8 -and $mode -eq 'canvas')
            if ($mode -eq 'world') {
                $world[$t]=@{state=$hashes[$t];pixels=$samples[$t].sha256}
            } elseif (!$Sprites -and ($world[$t].state -cne $hashes[$t] -or $world[$t].pixels -ceq $samples[$t].sha256)) {
                throw "World/Canvas must share simulation and use distinct projections at $t"
            }
        }
    }
    $metrics | ConvertTo-Json -Depth 5 | Set-Content "$dir/frames.json"
    $report=[ordered]@{mode=$mode;renderer=$renderer;msi=(Get-FileHash -LiteralPath $msi[0].FullName).Hash
        exe=(Get-FileHash -LiteralPath $exe).Hash;readbacks=$metrics.Count;vfx=$events.Count;zero=$zero;rgb=$diff}
    if ($Sprites -and $mode -eq 'canvas') {
        $report.resumes=@(Test-SpriteResume 1; Test-SpriteResume 2)
    }
    $report
}

$meta=& "$root/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project | ConvertFrom-Json
if ($meta.template -cne $template -or $meta.gameplay -cne 'src/gameplay.wang') { throw 'Unexpected gameplay fixture' }
$asset="$project/assets/particles.json"
if (Test-Path -LiteralPath $asset) { throw 'Expected a fresh template with particles absent' }
$modes=$Sprites ? @('off','canvas') : @('off','world','canvas')
$results=foreach ($mode in $modes) {
    $dir=[IO.Directory]::CreateDirectory("$run/$mode").FullName
    if ($mode -ne 'off' -or $Disabled) {
        [ordered]@{format='blackengine.particles/1';enabled=($mode -ne 'off');canvas=($mode -eq 'canvas' -or $Sprites.IsPresent)
            seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'} |
            ConvertTo-Json | Set-Content -LiteralPath $asset -Encoding utf8NoBOM
        Copy-Item -LiteralPath $asset -Destination $dir
    }
    Write-Host "Packaging $template $GraphicsBackend $mode"
    & "$root/tools/player.ps1" windows -Project $project -GraphicsBackend $GraphicsBackend -OutDir "$dir/windows" *> "$dir/build.log"
    Test-Player $dir $mode
}
[ordered]@{format='be.player-particles/1';template=$template;backend=$GraphicsBackend;explicitlyDisabled=$Disabled.IsPresent;variants=$results} |
    ConvertTo-Json -Depth 9 | Set-Content "$run/report.json"
Write-Host "PASS $template $GraphicsBackend particle readbacks: $run/report.json"
