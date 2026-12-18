#requires -Version 7.5
# Invoke under scripts/guard.ps1 with a deadline. Only the temporary Demo2D
# player's own hidden --verify window receives input. No package or install.
param([ValidateSet('wgl','d3d12')][string]$GraphicsBackend='wgl')
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
$root=(Get-Item -LiteralPath "$PSScriptRoot/../..").FullName
. "$root/scripts/guard.ps1"
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/renderer-probe.ps1"

function Start-PointerVerifier([string]$Mode='--verify') {
    $start=[Diagnostics.ProcessStartInfo]::new($exe)
    $start.ArgumentList.Add($Mode)
    $start.Environment['LOCALAPPDATA']=$lease.FullName
    $start.WorkingDirectory=$dir
    $start.UseShellExecute=$false
    $start.CreateNoWindow=$true
    $start.KillOnParentExit=$true
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    return [Diagnostics.Process]::Start($start)
}
function Close-PointerVerifier([Diagnostics.Process]$Child) {
    try {
        if (!$Child.HasExited) {
            try { $Child.StandardInput.Close() } catch [IO.IOException] { }
            if (!$Child.WaitForExit(3000)) {
                $Child.Kill()
                if (!$Child.WaitForExit(5000)) { throw 'Pointer verifier failed to exit' }
            }
        }
    } finally { $Child.Dispose() }
}
function Assert-InvalidPacket([byte[]]$Packet,[string]$Mode='--verify') {
    $child=Start-PointerVerifier $Mode
    try {
        $drain=$child.StandardOutput.BaseStream.CopyToAsync([IO.Stream]::Null)
        $errors=$child.StandardError.ReadToEndAsync()
        $child.StandardInput.BaseStream.Write($Packet,0,$Packet.Length)
        $child.StandardInput.Close()
        if (!$child.WaitForExit(20000) -or !$drain.Wait(3000) -or !$errors.Wait(3000) -or $child.ExitCode -ne 17) {
            throw "Verifier did not reject malformed pointer packet in $Mode"
        }
    } finally { Close-PointerVerifier $child }
}
function Send-Point([string]$Tag,[string]$Phase,[int]$X,[int]$Y,[int]$Dragging,[int]$Drag,[int]$Taps) {
    $null=Read-Frame $Tag -Pointer $Phase -X $X -Y $Y
    $row=$metrics[-1].pointer
    $row.dragging=$Dragging
    $row.drag=$Drag
    $row.taps=$Taps
}
function Step-Pointer([string]$Tag,[int]$Buttons,[switch]$Png) {
    $hash=Read-Frame $Tag -ElapsedNs 16666667 -Png:$Png
    $metrics[-1].expected=$Buttons
    return $hash
}
function Reset-Pointer([string]$Tag) {
    Send-Point "$Tag-down" Down ($frameWidth-1) 0 0 0 128
    Send-Point "$Tag-up" Up ($frameWidth-1) 0 0 0 128
    return Step-Pointer $Tag 128
}
function Assert-PointerTrace {
    $events=[regex]::Matches($playerLog,'(?m)^POINTER phase=(\d+) x=(\d+) y=(\d+) dragging=(\d+) drag=(\d+) taps=(\d+) originX=(\d+) originY=(\d+)\r?$')
    $index=0
    foreach ($row in $metrics) {
        if ($row.Contains('expected') -and ($row.state.ticks -ne 1 -or $row.state.buttons -ne $row.expected)) {
            throw "Wrong Wang action or tick count at $($row.tag)"
        }
        if (!$row.Contains('pointer')) { continue }
        if ($index -ge $events.Count) { throw "Missing pointer readback at $($row.tag)" }
        $match=$events[$index]
        $index++
        $column=1
        foreach ($key in 'phase','x','y','dragging','drag','taps') {
            if ($row.pointer[$key] -ne [int]$match.Groups[$column].Value) { throw "Unexpected $key at $($row.tag)" }
            $column++
        }
        if ($row.pointer.phase -eq 1 -and $row.pointer.dragging -and
            ($row.pointer.x -ne [int]$match.Groups[7].Value -or $row.pointer.y -ne [int]$match.Groups[8].Value)) {
            throw "Window drag origin differs from the requested client point at $($row.tag)"
        }
    }
    if ($index -ne $events.Count) { throw 'Extra pointer samples' }
    return $index
}

$id=[guid]::NewGuid().ToString('N')
$marker=$native=$exe=''
$lease=New-BeRunCache
try {
    $project=Join-Path $lease.FullName 'Game'
    $session=Join-Path $root "build/graph-preview/$id"
    $dir=[IO.Directory]::CreateDirectory("$session/proof").FullName
    $marker=Join-Path $session '.be-pointer-owner'
    [IO.File]::WriteAllText($marker,$id)
    $native=Join-Path $session 'native'
    $exe=Join-Path $native 'LivePlayer.exe'
    "Pointer evidence: $dir"
    & "$root/tools/templates.ps1" -Action Create -Id demo2d -ScenePreset gameplay -Project $project
    & "$root/tools/player.ps1" windows -Project $project -PreviewOnly -OutDir $native -GraphicsBackend $GraphicsBackend
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $exe -PathType Leaf)) { throw 'Native pointer preview build failed' }
    $settings=Get-Content -LiteralPath "$project/game.settings.json" -Raw | ConvertFrom-Json
    if ($settings.speed -ne 1) { throw 'Expected a standard Demo2D project at speed 1' }
    $frameWidth,$frameHeight=if ($settings.width -lt $settings.height) {540,960} else {960,540}
    $frame=[byte[]]::new($frameWidth*$frameHeight*4)
    $metrics=[Collections.Generic.List[object]]::new()
    $states=@{}
    $game=$true
    # Invalid client arguments must be detected before touching any stream.
    foreach ($request in @(
        @{Pointer='Move';X=0},@{Pointer='Up';X=-1;Y=1},@{Pointer='Down';X=0;Y=$frameHeight},
        @{Pointer='Move';X=$frameWidth;Y=0},@{Pointer='Move';X=1.5;Y=2},@{Pointer='Down';X=0;Y=0;VirtualKey=65}
    )) {
        try { $null=Read-Frame invalid @request; throw 'Invalid pointer request accepted' }
        catch { if ($_.Exception.Message -notlike 'Pointer *') { throw } }
    }
    $proc=Start-PointerVerifier
    try {
        $trace=$proc.StandardError.ReadToEndAsync()
        $initial=Read-Frame open 0 -Png
        $null=Read-Frame focus 65
        Send-Point hover Move 0 0 0 0 0
        Send-Point press Down 271 277 1 0 0
        Send-Point left Move 220 277 1 1 1
        $null=Read-Frame blur 70
        $null=Read-Frame refocus 65
        $null=Step-Pointer cleared 0
        $null=Read-Frame oldDrag 74
        $null=Step-Pointer legacyLeft 1
        $baseline=Reset-Pointer rewind
        if ($baseline -cne $initial) { throw 'Coordinate reset failed to restore the starting pixels' }
        $prior=''
        foreach ($round in 1,2) {
            $x0=300+$round*37
            $y0=314+$round*21
            Send-Point "down$round" Down $x0 $y0 1 0 0
            Send-Point "dead$round" Move ($x0+6) $y0 1 0 0
            $null=Step-Pointer "neutral$round" 0
            Send-Point "move$round" Move ($x0+7) $y0 1 2 2
            $null=Step-Pointer "right$round" 2
            $held=Step-Pointer "held$round" 2 -Png:($round -eq 1)
            if ($held -ceq $initial -or ($prior -and $held -cne $prior)) { throw 'Drag pixels were unchanged or non-repeatable' }
            $prior=$held
            Send-Point "diagonal$round" Move ($x0+14) ($y0-20) 1 6 6
            $null=Step-Pointer "upRight$round" 6
            Send-Point "up$round" Up ($frameWidth-1) ($frameHeight-1) 0 0 0
            $null=Step-Pointer "released$round" 0
            if ((Reset-Pointer "reset$round") -cne $baseline) { throw 'Repeated point reset changed pixels' }
        }
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(10000) -or !$trace.Wait(3000) -or $proc.ExitCode) { throw 'Native pointer test did not exit cleanly' }
        $playerLog=$trace.Result
    } finally { Close-PointerVerifier $proc }
    $playerLog | Set-Content -LiteralPath "$dir/renderer.txt"
    $renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
    Get-GameTrace 0
    $points=Assert-PointerTrace
    foreach ($round in 1,2) {
        $right=$states["right$round"]; $held=$states["held$round"]
        $diagonal=$states["upRight$round"]; $release=$states["released$round"]
        if ($right.x -le $states["neutral$round"].x -or $held.x -le $right.x -or
            $diagonal.y -eq $held.y -or $release.x -ne $diagonal.x -or $release.y -ne $diagonal.y -or
            $states["reset$round"].tick -ne 0) { throw "Movement, release or reset mismatch in round $round" }
    }
    # Exercise the native decoder independently of the PowerShell validator.
    Assert-InvalidPacket ([byte[]]@(65,77,0,0,128,0,0))
    Assert-InvalidPacket ([byte[]]@(65,77,3,1,0,1,0))
    Assert-InvalidPacket ([byte[]]@(65,77,1,1,0))
    Assert-InvalidPacket ([byte[]]@(65,77,2,1,0,1,0))
    Assert-InvalidPacket ([byte[]]@(65,77,1,1,0,1,0,77,1,1,0,1,0))
    Assert-InvalidPacket ([byte[]]@(65,70,77,0,1,0,1,0))
    Assert-InvalidPacket ([byte[]]@(65,77,0,1,0,1,0)) '--verify-reference'
    [ordered]@{template='demo2d';renderer=$renderer;sha256=(Get-FileHash -LiteralPath $exe).Hash
        width=$frameWidth;height=$frameHeight;points=$points;rejections=7;frames=$metrics} |
        ConvertTo-Json -Depth 7 | Set-Content -LiteralPath "$dir/pointer.json"
    "PASS: $points pointer samples, $($metrics.Count) native readbacks, 7 rejected packets"
} finally {
    Close-BeRunCache $lease
    # Keep only the evidence. Never recursively remove a native build path.
    if ($marker -and [IO.File]::Exists($marker) -and !(Get-Item -LiteralPath $session -Force).LinkType -and
        !(Get-Item -LiteralPath $marker -Force).LinkType -and [IO.File]::ReadAllText($marker) -ceq $id -and
        [IO.Directory]::Exists($native) -and !(Get-Item -LiteralPath $native -Force).LinkType) {
        if ([IO.File]::Exists($exe)) { Remove-Item -LiteralPath $exe -Force }
        if (![IO.Directory]::GetFileSystemEntries($native).Length) { [IO.Directory]::Delete($native) }
    }
}
