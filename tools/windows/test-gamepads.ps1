#requires -Version 7.5
# Builds fresh, isolated native previews or MSI payloads. No installation, focus
# changes, synthetic desktop events, driver or physical controller required.
param([ValidateSet('demo2d','demo3d')][string[]]$Template=@('demo2d','demo3d'),
      [ValidateSet('default','custom')][string[]]$Binding=@('default','custom'),
      [ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl',[switch]$Package,[switch]$Direct)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/renderer-probe.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
if ($Direct -and $Package) { throw 'Direct tests use private previews only' }
. "$PSScriptRoot/input-probe.ps1"
function Step-Pad([string]$Tag,[int]$Mask,[int]$Ticks=1) {
    $ns=if ($Ticks -eq 8) {133333334} else {16666667}
    $null=Read-Frame $Tag -ElapsedNs $ns -Png:($Tag -in 'move','picked','reset','choice')
    $metrics[-1].expected=$Mask
    $metrics[-1].ticks=$Ticks
}
function Test-DefaultInputs {
    Send-Pad 0xC0 -LeftTrigger 255 -RightTrigger 255 -RX -32768 -RY 32767
    Step-Pad unbound 0
    if (!$sprites) {
        Send-Pad 8
        Step-Pad east1 2 8
        Step-Pad east2 2 8
        Step-Pad east3 2 8
        Send-Pad 0x1000
        Step-Pad picked 64
        Step-Pad heldPickup 64
    }
    Send-Pad 0x10
    Step-Pad startOnly 0
    Send-Pad 0x20
    Step-Pad backOnly 0
    Send-Pad 0x30
    Step-Pad reset 128
    Send-Pad 0x30
    Step-Pad heldReset 0
    Send-Pad 0x20
    Send-Pad 0x30
    Step-Pad resetBatch 128 8
    Send-Pad
    # Independent D-pad and analog latches. An inactive axis must not
    # inherit a digital direction in the 25-35% hysteresis band.
    Send-Pad 5
    Step-Pad leftUp 5
    Send-Pad 0 -10000 10000
    Step-Pad centerBand 0
    Send-Pad 10
    Step-Pad rightDown 10
    Send-Pad 0 11468 -11468
    Step-Pad below 0
    Send-Pad 0 11469 -11469
    Step-Pad engage 10
    Send-Pad 0 8192 -8193
    Step-Pad hysteresis 10
    Send-Pad 0 8191 -8192
    Step-Pad releaseThreshold 0
    Send-Pad 0 -32768 32767
    Step-Pad extremes 5
    Send-Pad 0 -8192 8191
    Step-Pad centered 0
    Send-Pad 0x4000
    Step-Pad west 16
    Send-Pad 0x4100
    Step-Pad duplicateWest $(if ($sprites){0}else{16})
    Send-Pad
    Send-Pad 0x100
    Step-Pad leftBumper 16
    Send-Pad 0x8000
    Step-Pad north 32
    Send-Pad
    Send-Pad 0x200
    Step-Pad rightBumper 32
    Send-Pad 0x1000
    Step-Pad south 64
    Send-Pad 0x1000
    Step-Pad repeatedSouth $(if ($sprites){0}else{64})
    Send-Pad 0x2000
    Step-Pad eastFaceIgnored 0
    $null=Read-Frame keyDown -VirtualKey 68 -Press
    Send-Pad 1
    Step-Pad union 6
    Send-Pad 0x34
    Send-Pad -Slot 255
    Step-Pad disconnected 2
    $null=Read-Frame keyUp -VirtualKey 68
    Send-Pad 0x34
    Send-Pad 2 -Slot 1
    Step-Pad replaced 8
    Send-Pad 0x34
    Send-Pad 0x34 -Authority 2
    Step-Pad siblingFocus 0
    Send-Pad 0x34
    Send-Pad 0x34 -Authority 1
    Step-Pad background 0
    Send-Pad 0x34
    $null=Read-Frame lost 70
    Send-Pad 0x34
    Step-Pad suspended 0 0
    $null=Read-Frame restored 65
    Step-Pad noStaleTap 0
    Send-Pad 0x34
    Send-Pad
    Step-Pad chordTap 129
    Step-Pad consumed 0
    if ($sprites) {
        # Hold X throughout battle. The first upgrade must stop and wait
        # for a fresh edge; releasing and tapping X selects the first card.
        Send-Pad 0x4000
        Step-Pad beforeBattle 16
        $null=Read-Frame battle1 85
        $null=Read-Frame battle2 85
        $cards=Read-Frame cards 85 -Png
        Send-Pad 0x4000
        Step-Pad waiting 0
        Send-Pad
        Send-Pad 0x4000
        Send-Pad
        Step-Pad choice 16
        if ($metrics[-1].sha256 -ceq $cards) { throw 'Card selection did not change GPU output' }
    }
}
function Test-CustomInputs {
    Send-Pad 4
    Step-Pad left 8
    Send-Pad 8
    Step-Pad right 4
    Send-Pad 1
    Step-Pad up 2
    Send-Pad 2
    Step-Pad down 1
    Send-Pad 0 -32768 32767
    Step-Pad leftAnalog 10
    Send-Pad 0 32767 -32768
    Step-Pad rightAnalog 5
    Send-Pad 0x1000
    Step-Pad disabledSouth 0
    Send-Pad 0x2000
    Step-Pad multiEast 17
    Step-Pad multiHeld ($sprites ? 1 : 17)
    Send-Pad 0x4000
    Step-Pad west 32
    Send-Pad 0x8000
    Step-Pad north 16
    Send-Pad 0x100
    Step-Pad bumper 64
    Send-Pad 0x300
    Step-Pad aliasPressed ($sprites ? 0 : 64)
    Send-Pad 0x200
    Step-Pad aliasReleased ($sprites ? 0 : 64)
    Send-Pad 0x40
    Step-Pad leftClick 5
    Send-Pad 0x80
    Step-Pad rightClick 10
    Send-Pad -LeftTrigger 89 -RightTrigger 89
    Step-Pad triggerBelow 0
    Send-Pad -LeftTrigger 90
    Step-Pad triggerLeft 16
    Send-Pad -LeftTrigger 64 -RightTrigger 90
    Step-Pad triggerOverlap ($sprites ? 2 : 18)
    Send-Pad -LeftTrigger 63 -RightTrigger 64
    Step-Pad triggerRight 2
    Send-Pad -RightTrigger 63
    Step-Pad triggerRelease 0
    Send-Pad -LeftTrigger 90
    Step-Pad triggerRearm 16
    Send-Pad -RX -32768 -RY 32767
    Step-Pad aimUpperLeft 12
    Send-Pad -RX 11468 -RY -11468
    Step-Pad aimBelow 0
    Send-Pad -RX 11469 -RY -11469
    Step-Pad aimLowerRight 3
    Send-Pad -RX 8192 -RY -8193
    Step-Pad aimHeld 3
    Send-Pad -RX 8191 -RY -8192
    Step-Pad aimReleased 0
    Send-Pad -RightTrigger 255 -RX 10000
    Step-Pad triggerAlias 2
    Send-Pad -RX 10000
    Step-Pad independentLatch 0
    Send-Pad -RX 32767
    Send-Pad -RightTrigger 255 -Authority 1
    Step-Pad background 0
    Send-Pad -RX 10000
    Step-Pad foreground 0
    Send-Pad 0x30 -LeftTrigger 255 -RightTrigger 255
    Send-Pad -Slot 255
    Step-Pad unplugged 0
    Send-Pad 0x30 -LeftTrigger 255 -RightTrigger 255
    Step-Pad reset 146
    Step-Pad resetHeld ($sprites ? 2 : 18)
}
function Test-Pad([string]$Id,[string]$Mode) {
    $session=[IO.Directory]::CreateDirectory("$root/build/graph-preview/$([guid]::NewGuid().ToString('N'))").FullName
    $dir=[IO.Directory]::CreateDirectory("$session/proof").FullName
    $project="$session/Game"
    $sprites=$Id -eq 'demo2d'
    "$Id $Mode gamepad evidence: $dir"
    & "$root/tools/templates.ps1" -Action Create -Id $Id -ScenePreset gameplay -Project $project
    $custom=$Mode -eq 'custom'
    if ($custom) {
        [ordered]@{
            format='be.gamepad/1'; left=8; right=4; up=2; down=1
            south=0; east=17; west=32; north=16; lb=64; rb=64; lt=16; rt=2
            ls=5; rs=10; aimLeft=8; aimRight=2; aimUp=4; aimDown=1
        } | ConvertTo-Json | Set-Content -LiteralPath "$project/gamepad.settings.json" -Encoding utf8NoBOM
    }
    if ($Direct) { Build-DirectPreview }
    else { & "$root/tools/player.ps1" windows -PreviewOnly:(!$Package) -Project $project -OutDir "$session/native" -GraphicsBackend $GraphicsBackend }
    $exe=$Package ? "$session/native/BlackEnginePlayer.exe" : "$session/native/LivePlayer.exe"
    if ($LASTEXITCODE -or ![IO.File]::Exists($exe)) {throw 'Build failed'}
    $msiHash=$null
    if ($Package) {
        $wix=if ($env:WIX_EXE) { $env:WIX_EXE }
            elseif (Test-Path "$root/build/wix5/wix.exe") { "$root/build/wix5/wix.exe" }
            else { (Get-Command wix -CommandType Application).Source }
        $msi=@(Get-ChildItem -LiteralPath "$session/native" -Filter '*.msi' -File)
        if ($msi.Count -ne 1) { throw 'Expected one MSI' }
        & $wix msi decompile -x "$dir/payload" -o "$dir/installer.wxs" $msi[0].FullName
        if ($LASTEXITCODE) { throw 'MSI extraction failed' }
        $contents=@(Get-ChildItem "$dir/payload" -File -Recurse | Get-FileHash)
        if ((Get-FileHash $exe).Hash -cnotin $contents.Hash) { throw 'MSI omitted or changed the player' }
        $msiHash=(Get-FileHash $msi[0].FullName).Hash
    }
    $game=$true
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $frameWidth=960
    $frameHeight=540
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $start=[Diagnostics.ProcessStartInfo]::new($exe,'--verify')
    $start.Environment['LOCALAPPDATA']=$session
    $start.WorkingDirectory="$session/native"
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    try {
        $initial=Read-Frame open 0 -Png
        $null=Read-Frame focus 65
        if ($custom) { Send-Pad -RightTrigger 255 } else { Send-Pad 8 }
        $proc.Refresh()
        $dlls=@($proc.Modules | Where-Object { $_.ModuleName -match '^xinput(1_4|9_1_0)\.dll$' })
        if (!$dlls.Count) { throw 'No loaded XInput module' }
        foreach ($dll in $dlls) {
            if ([IO.Path]::GetDirectoryName($dll.FileName) -ine [Environment]::SystemDirectory) {
                throw 'Expected a system XInput module'
            }
        }
        Send-Pad
        Step-Pad move 2 8
        Step-Pad released 0
        if ($custom) {
            Test-CustomInputs
        } else {
            Test-DefaultInputs
        }
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(10000) -or $proc.ExitCode) {throw 'Native gamepad probe did not exit cleanly'}
        $playerLog=$trace.Result
        $playerLog | Set-Content "$dir/renderer.txt"
        if ($playerLog -notmatch 'XInput system API checked; simulated input only') { throw 'Missing OS API check' }
        $renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
        Get-GameTrace 0
        $tests=@($metrics|Where-Object { $_.Contains('expected') })
        [ordered]@{
            template=$Id; binding=$Mode; direct=[bool]$Direct; renderer=$renderer; msi=$msiHash; simulated=$true; executable=(Get-FileHash $exe).Hash
            modules=@($dlls.FileName); frames=$metrics.Count; tests=$tests
        } | ConvertTo-Json -Depth 6 | Set-Content "$dir/gamepads.json"
        foreach ($row in $tests) {
            if ($row.state.buttons -ne $row.expected -or $row.state.ticks -ne $row.ticks) {
                throw "$($row.tag): expected $($row.expected)/$($row.ticks), got $($row.state.buttons)/$($row.state.ticks)"
            }
        }
        $x=if ($sprites){64+46/60}else{0.08}
        if ([Math]::Abs($states.move.x-$x) -gt 0.001 -or $states.released.x -ne $states.move.x -or
            $tests[0].sha256 -ceq $initial) { throw 'Tap did not move exactly one step during an 8-tick batch' }
        if ($custom) {
            if (($sprites ? $states.resetHeld.tick : $states.resetHeld.phase) -ne 1) { throw 'Mapped reset was not edge-triggered' }
        } elseif ($sprites) {
            if ($states.reset.tick -ne 0 -or $states.heldReset.tick -ne 1 -or $states.resetBatch.tick -ne 7) {
                throw '2D reset was not edge-triggered'
            }
            if ($states.cards.status -ne 1 -or $states.cards.choices -ne 3 -or
                $states.waiting.status -ne 1 -or $states.choice.status -ne 0) {
                throw '2D upgrade did not wait for an explicit choice'
            }
        } elseif ($states.picked.score -ne 1 -or $states.reset.score -ne 0 -or
            $states.heldReset.phase -ne 1 -or $states.resetBatch.phase -ne 7) {
            throw '3D pickup/reset failed'
        }
        "$Id $Mode PASS: $($tests.Count) input assertions, $($metrics.Count) native $($renderer.Backend) readbacks, simulated pad only"
    } finally {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $proc.Dispose()
    }
}
foreach ($id in $Template) {
    foreach ($mode in $Binding) { Test-Pad $id $mode }
}
