#requires -Version 7.5
# Fresh native builds, or an already-built Editor QA template (A off, J left,
# K right+action). Only send Win32 messages to the verifier's own hidden HWND.
param([ValidateSet('demo2d','demo3d')][string[]]$Template=@('demo2d','demo3d'),
      [ValidateSet('default','custom')][string[]]$Binding=@('default','custom'),
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl',
      [switch]$Package,[switch]$Direct,[string]$Project)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/renderer-probe.ps1"
. "$PSScriptRoot/input-probe.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
if ($Direct -and $Package) { throw 'Direct tests use private previews only' }

function Send-Key([byte]$Key,[switch]$Down,[int]$Cue=0) {
    $null=Read-Frame "key-$Key-$($metrics.Count)" -VirtualKey $Key -Press:$Down
    $metrics[-1].cue=$Cue
}
function Step-Keys([string]$Tag,[int]$Mask,[int]$Ticks=1) {
    $ns=[long][math]::Ceiling($Ticks*1e9/60)
    $null=Read-Frame $Tag -ElapsedNs $ns -Png:($Tag -in 'tap','action','waiting','choice')
    $metrics[-1].expected=$Mask
    $metrics[-1].ticks=$Ticks
}
function Test-Events {
    $custom=$Mode -ne 'default'
    $extended=$Mode -eq 'custom'
    $right=$extended ? 105 : 68 # Numpad9 / D
    $left=$custom ? 74 : 65    # J / A
    $action=$extended ? 88 : ($sprites ? 99 : 32) # X / Numpad3 / Space
    Send-Key $right -Down
    Send-Key $right
    Step-Keys tap 2 8
    Step-Keys released 0

    $unbound=$custom ? 65 : 74
    Send-Key $unbound -Down
    Step-Keys disabled 0
    Send-Key $unbound
    Send-Key 37 -Down
    Send-Key $left -Down
    Step-Keys both 1
    Send-Key 37
    Step-Keys leftAlias 1
    Send-Pad 1
    Step-Keys padUnion 5
    Send-Pad -Slot 255
    Step-Keys padGone 1
    if ($sprites) {
        $null=Read-Frame drag 74
        Send-Key $left
        Step-Keys pointerTap 1
    } else { Send-Key $left }
    Step-Keys neutral 0

    if ($custom) {
        $alias=$extended ? 76 : ($sprites ? 49 : 81) # L / 1 / Q
        Send-Key 75 -Down -Cue ([int]$sprites)
        Step-Keys chord 18
        Send-Key 75 -Down
        Step-Keys chordHeld ($sprites ? 2 : 18)
        Send-Key $alias -Down
        Send-Key 75
        Step-Keys actionAlias ($sprites ? 0 : 16)
        Send-Key $alias
    }
    if ($extended) {
        Send-Key 68 -Down
        Step-Keys dRebound 8
        Send-Key 68
        foreach ($vk in 39,32,49,97) { Send-Key $vk -Down; Send-Key $vk }
        Step-Keys stockDisabled 0
        Send-Key 80 -Down # P without Ctrl remains a gameplay key
        Send-Key 80
        Step-Keys plainP 5
        Send-Key 90 -Down
        Send-Key 90
        Step-Keys lastLetter 2
    }
    Send-Key 50 -Down -Cue ($extended ? 0 : ($sprites ? 1 : 2))
    Send-Key 50
    Step-Keys digitTwo ($extended ? 2 : ($sprites ? 32 : 0))
    Send-Key 98 -Down -Cue ($sprites ? 1 : 2)
    Send-Key 98
    Step-Keys padTwo ($sprites ? 32 : 0)

    Send-Key $left -Down
    Send-Key 82 -Down
    $null=Read-Frame lost 70
    Send-Key $action -Down
    $null=Read-Frame focusAgain 65
    Step-Keys noStale 0
    Send-Key 82 -Down
    Step-Keys resetBatch 128 8
    Step-Keys heldReset 0
    Send-Key 82
    Send-Key 82 -Down
    Send-Key 82
    Step-Keys restart 128
    if ($sprites) {
        # A held choice must not auto-select when the upgrade first opens.
        $alias=$extended ? 89 : 51
        Send-Key $action -Down -Cue 1
        Step-Keys action 64
        foreach ($n in 1..3) { $null=Read-Frame "battle$n" 85 }
        Send-Key $alias -Down
        Send-Key $action
        Step-Keys waiting 0
        $cards=$metrics[-1].sha256
        Send-Key $alias
        Send-Key $action -Down -Cue 1
        Send-Key $action
        Step-Keys choice 64
        if ($metrics[-1].sha256 -ceq $cards) { throw 'Choice did not change GPU pixels' }
    } else {
        Send-Key $right -Down
        foreach ($n in 1..3) { Step-Keys "move$n" 2 8 }
        Send-Key $right
        Send-Key $action -Down -Cue 1
        Step-Keys action 64
        Step-Keys heldPickup 64
        Send-Key $action
    }
}
function Test-Keyboard([string]$Id,[string]$Mode,[string]$Existing) {
    $session=[IO.Directory]::CreateDirectory("$root/build/graph-preview/$([guid]::NewGuid().ToString('N'))").FullName
    $dir=[IO.Directory]::CreateDirectory("$session/proof").FullName
    "$Id $Mode keyboard evidence: $dir"
    $sprites=$Id -eq 'demo2d'
    if ($Existing) {
        $project=$Existing
        $keys=& "$root/tools/keyboard-map.ps1" -Project $project -Sprites:$sprites
        $expected=& "$root/tools/keyboard-map.ps1" -Map $null -Sprites:$sprites
        $expected[0]=0; $expected[9]=1; $expected[10]=18
        if (($keys -join ',') -cne ($expected -join ',')) { throw 'Expected the Editor keyboard QA mapping' }
    } else {
        $project="$session/Game"
        & "$root/tools/templates.ps1" -Action Create -Id $Id -ScenePreset gameplay -Project $project
        if ($Mode -eq 'custom') {
            [ordered]@{
                format='be.keyboard/1'; KeyA=0; KeyJ=1; KeyK=18; KeyL=16; KeyD=8; ArrowRight=0
                KeyP=5; KeyX=64; KeyY=64; KeyZ=2; Space=0; Digit1=0; Digit2=2; Numpad1=0; Numpad9=2
            } | ConvertTo-Json | Set-Content -LiteralPath "$project/keyboard.settings.json" -Encoding utf8NoBOM
        }
        if ($Direct) { Build-DirectPreview }
        elseif ($Package) {
            & "$root/tools/templates.ps1" -Action Build -Project $project -GraphicsBackend $GraphicsBackend
        } else {
            & "$root/tools/player.ps1" windows -PreviewOnly -Project $project -OutDir "$session/native" -GraphicsBackend $GraphicsBackend
        }
        if ($LASTEXITCODE) { throw 'Native keyboard build failed' }
    }
    if ($Package -or $Existing) {
        $null=& "$PSScriptRoot/check-profiles.ps1" -Project $project -GraphicsBackend $GraphicsBackend
        $exe="$project/build/player/Game.exe"
    } else { $exe="$session/native/LivePlayer.exe" }
    $game=$true
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $settings=Get-Content -Raw -LiteralPath "$project/game.settings.json" | ConvertFrom-Json
    if ($settings.speed -ne 1) { throw 'Use an official gameplay template at speed 1' }
    $frameWidth,$frameHeight=if ($settings.width -lt $settings.height) {540,960} else {960,540}
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
    $start.Environment['LOCALAPPDATA']=$session
    $start.WorkingDirectory=$dir
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    try {
        $initial=Read-Frame open 0 -Png
        $null=Read-Frame focus 65
        Test-Events
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(10000) -or $proc.ExitCode) { throw 'Native keyboard probe did not exit cleanly' }
        $playerLog=$trace.Result
        $playerLog | Set-Content "$dir/renderer.txt"
        $renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
        Get-GameTrace 0
        if ($playerLog -match 'Keyboard: standard replay|XAudio2 failed|BE5 play cue=\d+ gain=(?!0 )') {
            throw 'Wrong keyboard path or audio device failure'
        }
        # A key message follows its own GAME trace, before the next readback.
        $parts=[regex]::Split($playerLog,'(?m)^GAME ')
        for ($i=0;$i -lt $metrics.Count;++$i) {
            $row=$metrics[$i]
            if (!$row.Contains('cue')) { continue }
            $cues=[regex]::Matches($parts[$i+1],'(?m)^BE5 (play|missing) cue=(\d+)')
            if ($cues.Count -ne [int]($row.cue -ne 0) -or ($row.cue -and
                ([int]$cues[0].Groups[2].Value -ne $row.cue -or ($row.cue -eq 1 -and $cues[0].Groups[1].Value -ne 'play')))) {
                throw "Unexpected action sound at $($row.tag), expected cue $($row.cue)"
            }
        }
        $tests=@($metrics | Where-Object { $_.Contains('expected') })
        [ordered]@{
            template=$Id; binding=$Mode; renderer=$renderer; executable=(Get-FileHash $exe).Hash
            direct=[bool]$Direct; packaged=[bool]$Package; simulated=$true; frames=$metrics.Count; tests=$tests
        } | ConvertTo-Json -Depth 6 | Set-Content "$dir/keyboard.json"
        foreach ($row in $tests) {
            if ($row.state.buttons -ne $row.expected -or $row.state.ticks -ne $row.ticks) {
                throw "$($row.tag): expected $($row.expected)/$($row.ticks), got $($row.state.buttons)/$($row.state.ticks)"
            }
        }
        $x=$sprites ? (64+46/60) : 0.08
        if ([math]::Abs($states.tap.x-$x) -gt 0.001 -or $states.released.x -ne $states.tap.x -or
            $tests[0].sha256 -ceq $initial) { throw 'Tap did not move exactly one step in eight ticks' }
        $clock=$sprites ? 'tick' : 'phase'
        if ($states.resetBatch[$clock] -ne 7 -or $states.heldReset[$clock] -ne 8 -or $states.restart[$clock] -ne 0) {
            throw 'Restart was not edge-triggered'
        }
        if ($sprites) {
            if ($states.waiting.status -ne 1 -or $states.choice.status -ne 0) { throw 'Upgrade choice failed' }
        } elseif ($states.move3.score -ne 0 -or $states.action.score -ne 1) { throw 'Pickup failed' }
        "$Id $Mode PASS: $($tests.Count) input assertions, $($metrics.Count) native $($renderer.Backend) readbacks, simulated keys only"
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $proc.Dispose()
    }
}
if ($Project) {
    if ($Package -or $Direct -or $PSBoundParameters.ContainsKey('Template') -or $PSBoundParameters.ContainsKey('Binding')) {
        throw 'Existing Editor QA projects do not require a build or template overrides'
    }
    $path=(Get-Item -LiteralPath $Project).FullName
    $meta=Get-Content -LiteralPath "$path/blackengine.project.json" -Raw | ConvertFrom-Json
    Test-Keyboard $meta.template editor $path
} else {
    foreach ($id in $Template) { foreach ($mode in $Binding) { Test-Keyboard $id $mode } }
}
