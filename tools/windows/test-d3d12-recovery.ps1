#requires -Version 7.5
# Isolated hardware-device loss: Recovery.exe only, no desktop input, installer,
# system driver changes or reset. The control and all faults use the same PE.
param([ValidateSet('both','demo2d','demo3d')][string]$Template='both',[switch]$Particles)
$ErrorActionPreference='Stop'
if ($Particles) {
    if ($Template -eq 'demo2d') { throw 'World particle recovery requires demo3d' }
    $Template='demo3d'
}
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Requires Windows x64' }
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/renderer-probe.ps1"

function New-RecoveryFixture {
    if ($Particles) {
        [ordered]@{
            format='blackengine.particles/1'; enabled=$true; canvas=$false
            seed=233; count=96; interval=24; life=100; x=-1500; y=1600; z=0; rgb='FF00FF'
        } | ConvertTo-Json -Compress | Set-Content -LiteralPath "$project/assets/particles.json" -Encoding utf8NoBOM
    }
    $identity=& "$root/tools/player-identity.ps1" -Project $project -RequireGraph
    $graph=& "$root/tools/cook-graph.ps1" -Graph "$project/assets/game.graph.json" -Cache "$run/cook"
    $stage=[IO.Directory]::CreateDirectory("$run/stage").FullName
    Copy-Item -LiteralPath "$root/wang.toml","$root/src" -Destination $stage -Recurse
    $entry="$stage/src/WindowsPlayer.wang"
    & "$root/tools/stage-game.ps1" -Project $project -Stage $stage -Entry $entry -Speed 1
    $assets=@{
        BaseTexture=$graph.Assets[$graph.Slots.main.texture].Path
        BaseScene=$graph.Assets[$graph.Slots.main.scene].Path
        BaseAudio=$graph.Assets[$graph.Slots.main.audio].Path
    }
    # A packaging request and a non-D3D12 preview must both fail at the
    # probe guard, before even resolving an output directory or installer.
    foreach ($api in 'd3d12','wgl') {
        $blocked=$false
        try {
            & "$PSScriptRoot/build.ps1" -Game -Entry $entry -RecoveryProbe -GraphicsBackend $api -PreviewOnly:($api -eq 'wgl') -OutDir "$run/invalid" @assets
        } catch {
            $expected=if ($api -eq 'wgl') {'Windows Player requires D3D12*'} else {'RecoveryProbe requires a private D3D12 preview*'}
            if ($_.Exception.Message -cnotlike $expected) { throw }
            $blocked=$true
        }
        if (!$blocked -or [IO.Path]::Exists("$run/invalid")) { throw "Probe isolation failed: $api" }
    }
    & "$PSScriptRoot/build.ps1" -Game -Project $project -Identity $identity -Entry $entry -PreviewOnly -OutDir "$run/native" -GraphicsBackend d3d12 -RecoveryProbe -Sprites:$sprites @assets
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $exe -PathType Leaf) -or
        @(Get-ChildItem "$run/native" -File).Count -ne 1) { throw 'Expected isolated Recovery.exe only' }

    # Derive both immutable packs through the actual project-bound updater.
    # At fault time, the player never has access to the signing key or feed.
    $signer=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
    try {
        [IO.File]::WriteAllBytes("$run/public.der",$signer.ExportSubjectPublicKeyInfo())
        foreach ($version in 1,2) {
            $group=if ($version -eq 1) { 'night' } else { 'main' }
            & "$root/tools/publish-bundle.ps1" -Project $project -Signer $signer -Version $version -CookCache "$run/cook" -OutDir "$run/feed"
            # The updater pins each explicit group to its own cache.
            & "$root/tools/update-bundle.ps1" -SourceDir "$run/feed" -Cache "$run/verified/$group" -Bucket 0 -PublicKey "$run/public.der" -ApplicationId $identity.applicationId -AssetGroup $group -Sprites:$sprites -Particles:$Particles
            Copy-Item -LiteralPath "$run/verified/$group/active.bepack" -Destination "$run/$group.bepack"
        }
    } finally { $signer.Dispose() }
    $bad=[IO.File]::ReadAllBytes("$run/main.bepack")
    $bad[-1]=$bad[-1] -bxor 1 # Only the trailing integrity digest is damaged.
    [IO.File]::WriteAllBytes("$run/torn.bepack",$bad)
}

function Switch-Pack([string]$Group) {
    [IO.File]::Copy("$run/$Group.bepack","$active.tmp")
    [IO.File]::Move("$active.tmp",$active,$true)
}

function Count-ParticlePixels {
    # A high-saturation magenta burst, absent from the ordinary gameplay palette.
    $n=0
    for ($i=0;$i -lt $frame.Length;$i+=4) {
        if ($frame[$i] -ge 210 -and $frame[$i+1] -le 60 -and $frame[$i+2] -ge 210) { ++$n }
    }
    return $n
}

function Replay {
    $initial=Read-Frame initial 0 -Png                       # draw 1
    if ($Particles) { $metrics[-1].magenta=Count-ParticlePixels }
    $null=Read-Frame focus 65
    $null=Read-Frame press -VirtualKey 68 -Press
    $null=Read-Frame step8 -ElapsedNs 133333334
    $null=Read-Frame step16 -ElapsedNs 133333334            # draw 5: held input
    $walk=Read-Frame walk -ElapsedNs 133333334 -Png
    $null=Read-Frame release -VirtualKey 68

    Switch-Pack night
    $night=Read-Frame night -Png                            # first update: texture/mesh 2
    Switch-Pack torn
    $torn=Read-Frame torn -Png                              # draw 9: no valid pack on disk
    if ($walk -eq $initial -or $night -eq $walk -or $torn -ne $night) { throw 'Lost motion, update or known-good night resources' }

    # Still running from the retained GPU generation: advance and consume input.
    if ($sprites) {
        $null=Read-Frame restartDown -VirtualKey 82 -Press
        $null=Read-Frame restartUp -VirtualKey 82
        $null=Read-Frame restart -ElapsedNs 16666667
        $null=Read-Frame arena1 85
        $null=Read-Frame arena2 85
        $null=Read-Frame upgrade 85
    }
    $key=$sprites ? 49 : 32
    $null=Read-Frame actionDown -VirtualKey $key -Press
    $null=Read-Frame actionUp -VirtualKey $key
    $action=Read-Frame action -ElapsedNs 16666667 -Png
    if ($Particles) {
        $metrics[-1].magenta=Count-ParticlePixels
        if ($metrics[-1].magenta -le $metrics[0].magenta) { throw 'Missing visible world particles after recovery' }
    }
    Switch-Pack main
    $repair=Read-Frame repaired -Png
    [IO.File]::Delete($active)
    if ($action -eq $repair -or (Read-Frame embedded) -ne $repair) { throw 'Did not repair and restore the embedded generation' }
    $null=Read-Frame resetDown -VirtualKey 82 -Press
    $null=Read-Frame resetUp -VirtualKey 82
    if ((Read-Frame reset -ElapsedNs 16666667) -ne $initial) { throw 'Reset did not reproduce initial pixels' }
}

function Invoke-Run([string]$Fault) {
    $dir=[IO.Directory]::CreateDirectory("$run/"+$Fault.Replace(':','-')).FullName
    $cache=[IO.Directory]::CreateDirectory("$dir/BlackEngine/Player").FullName
    $active="$cache/active.bepack"
    if ((Get-FileHash $exe).Hash -cne $exeHash) { throw 'Test executable changed' }
    $start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
    $start.WorkingDirectory=$dir
    $start.Environment['LOCALAPPDATA']=$dir
    [void]$start.Environment.Remove('BE_TEST_DX_LOSS')
    if ($Fault -ne 'control') { $start.Environment['BE_TEST_DX_LOSS']=$Fault }
    $start.WindowStyle='Hidden'
    $start.CreateNoWindow=$true
    $start.UseShellExecute=$false
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $frameWidth=960
    $frameHeight=540
    $frame=[byte[]]::new(4*$frameWidth*$frameHeight)
    $game=$true
    $fatal=$Fault -in 'repeat:2','burst:2'
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    try {
        if ($fatal) {
            $base=Read-Frame initial 0
            if ($Fault -eq 'burst:2') {
                if ((Read-Frame recovered1) -ne $base -or (Read-Frame recovered2) -ne $base) {
                    throw 'Budgeted recoveries lost the original frame'
                }
            }
            $proc.StandardInput.BaseStream.WriteByte(43)
            # A retry that accidentally publishes a second frame must fail the test.
            $extra=[IO.MemoryStream]::new()
            $drain=$proc.StandardOutput.BaseStream.CopyToAsync($extra)
        } else { Replay }
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(15000)) { throw "Timed out: $Fault" }
        $code=$proc.ExitCode
        $processId=$proc.Id
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $playerLog=$trace.GetAwaiter().GetResult()
        $playerLog | Set-Content "$dir/renderer.txt"
        $proc.Dispose()
    }
    $lines=$playerLog -split '\r?\n'
    $markers=@($lines -match '^\S+ renderer:')
    $expected=$Fault -eq 'control' ? 1 : $Fault -eq 'burst:2' ? 3 : 2
    if ($markers.Count -ne $expected -or ($markers -cne $markers[0])) { throw "Hardware renderer mismatch: $markers" }
    # Keep the ordinary one-device renderer validator strict. Each new device
    # must have reported the same adapter, hardware flag and feature level.
    $one=@($markers[0])+@($lines -notmatch '^\S+ renderer:')
    $renderer=Get-PlayerRenderer ($one -join [char]10) d3d12
    $summary=[ordered]@{fault=$Fault;pid=$processId;exit=$code;devices=$markers.Count;adapter=$renderer.Adapter}
    if ($fatal) {
        $drain.GetAwaiter().GetResult() | Out-Null
        if (!$code -or $extra.Length -or $playerLog -cnotmatch 'D3D12 recovery exhausted') { throw 'Repeated device loss did not fail closed' }
        if (($playerLog -cmatch 'two removals already recovered in 30 seconds') -ne ($Fault -eq 'burst:2')) { throw 'Wrong retry bound' }
        $extra.Dispose()
        return $summary
    }

    $recoveries=@($lines -cmatch '^D3D12 recovery=')
    if ($code -or $recoveries.Count -ne $expected-1 -or $playerLog -match 'recovery exhausted') { throw "Unexpected exit or retry: $Fault" }
    if ($Fault -ne 'control') {
        $stage=$Fault.Split(':')[0]
        if ($recoveries[0] -cnotmatch "^D3D12 recovery=1 stage=$stage resources=([1-9]\d*) Direct3D 12 .+ failed: .+ \(device 0x8[0-9A-F]{7}\)$") { throw "Missing real recovery at $Fault" }
        $summary.resources=[int]$Matches[1]
    }
    if (($lines -match '^BE4 active=') -join ',' -cne 'BE4 active=1,BE4 active=2' -or 'BE4 commits=2' -cnotin $lines) {
        throw "Unexpected activation sequence: $Fault"
    }
    Get-GameTrace 0
    if ($Particles) {
        # Each device retry consumes the original batch, never a second tick.
        $events=@($lines -cmatch '^VFX ')
        if ($events.Count -ne $metrics.Count) { throw "Unexpected particle frame count: $Fault" }
        $at=@{}
        for ($i=0;$i -lt $events.Count;++$i) {
            if ($events[$i] -cnotmatch '^VFX tick=(\d+) active=(\d+) canvas=0 hash=(-?\d+)$') {
                throw "Missing world emitter at frame $i"
            }
            $vfx=[ordered]@{tick=[int]$Matches[1];active=[int]$Matches[2];hash=$Matches[3]}
            $metrics[$i].state.vfx=$vfx
            $at[$metrics[$i].tag]=$vfx
        }
        if ($at.initial.tick -ne 0 -or $at.initial.active -or $at.step16.tick -ne 16 -or $at.step16.active -ne 96 -or
            $at.walk.tick -ne 24 -or $at.walk.active -ne 96 -or $at.torn.hash -cne $at.walk.hash -or
            $at.action.tick -ne 25 -or $at.action.active -ne 192 -or $at.reset.hash -cne $at.initial.hash) {
            throw "Particle clock, burst or reset changed: $Fault"
        }
        $summary.worldParticlePixels=$metrics.Where({$_.tag -eq 'action'})[0].magenta
    }
    $metrics | ConvertTo-Json -Depth 5 | Set-Content "$dir/frames.json"
    $x=$sprites ? 82.4 : 1.92
    if ([Math]::Abs($states.walk.x-$x) -gt 0.001 -or $states.torn.x -ne $states.walk.x -or
        $states.reset.buttons -ne 128 -or $states.reset.score -ne 0) { throw 'Incorrect motion or reset' }
    if ($sprites) {
        if ($states.upgrade.status -ne 1 -or $states.upgrade.choices -ne 3 -or $states.action.buttons -ne 16 -or
            $states.repaired.level -ne 2 -or $states.repaired.status -ne 0 -or $states.repaired.score -lt 1) { throw 'Lost sprite battle or choice' }
    } elseif ($states.action.buttons -ne 64 -or $states.repaired.targetYaw -ne 100 -or $states.repaired.score -ne 1) {
        throw 'Lost 3D pickup'
    }
    $summary.readbacks=$metrics.Count
    $summary.replay=$metrics | ForEach-Object {
        if ($_.pid -ne $processId) { throw 'Unexpected process switch' }
        [ordered]@{tag=$_.tag;state=$_.state;sha256=$_.sha256}
    } | ConvertTo-Json -Compress -Depth 6
    return $summary
}

foreach ($id in 'demo2d','demo3d') {
    if ($Template -ne 'both' -and $Template -ne $id) { continue }
    $sprites=$id -eq 'demo2d'
    $run=[IO.Directory]::CreateDirectory("$root/build/preview/$([guid]::NewGuid().ToString('N'))").FullName
    $project="$run/game"
    $exe="$run/native/Recovery.exe"
    "Recovery $id evidence=$run"
    & "$root/tools/templates.ps1" -Action Create -Id $id -ScenePreset gameplay -Project $project
    New-RecoveryFixture *> "$run/build.log"
    $exeHash=(Get-FileHash $exe).Hash
    $results=foreach ($fault in 'control','draw:5','texture:2','mesh:2','draw:9','repeat:2','burst:2') {
        if ($sprites -and $fault -eq 'mesh:2') { continue }
        $row=Invoke-Run $fault
        if ($fault -eq 'control') {
            $control=$row.replay
            $adapter=$row.adapter
        }
        if ($row.adapter -cne $adapter -or (!$row.exit -and $row.replay -cne $control)) {
            throw "Gameplay or readback differs from control: $id $fault"
        }
        $row.Remove('replay')
        $row
        Write-Host "PASS $id $fault pid=$($row.pid) devices=$($row.devices) exit=$($row.exit)"
    }
    [ordered]@{template=$id;exeSha256=$exeHash;runs=$results} | ConvertTo-Json -Depth 5 | Set-Content "$run/report.json"
}
