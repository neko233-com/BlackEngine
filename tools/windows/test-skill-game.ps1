#requires -Version 7.5
# Exercise only a freshly generated game and a private hidden HWND. No desktop input.
param([ValidateSet('d3d12','wgl')][string]$GraphicsBackend='d3d12',[switch]$VerifyInstall)
$ErrorActionPreference='Stop'
if (!$IsWindows -or ![Environment]::Is64BitProcess) { throw 'Requires Windows x64 and a hardware GPU' }
. "$PSScriptRoot/identity.ps1"
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/test-catalog.ps1"
. "$PSScriptRoot/renderer-probe.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
$dir=[IO.Directory]::CreateDirectory("$root/build/skill-win/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Evidence: $dir"
$project="$dir/game"
$out="$dir/windows"
& "$root/tools/new-skill-game.ps1" -Project $project *> "$dir/create.log"
$layout=Get-PlayerLayout (& "$root/tools/player-identity.ps1" -Project $project -RequireGraph)
& "$root/tools/player.ps1" windows -Project $project -GraphicsBackend $GraphicsBackend -OutDir $out *> "$dir/build.log"
$msi=Get-Item -LiteralPath "$out/blackengine-player-$($layout.Version)-windows-x64.msi"
$exe=Get-Item -LiteralPath "$out/BlackEnginePlayer.exe"
$probe=Get-Content -LiteralPath "$out/evidence/game.json" -Raw | ConvertFrom-Json
if ($probe.reference -ne $false -or $probe.moved.x -ne 1.92 -or $probe.pickup.score -ne 1) {
    throw 'Packaged skill project failed the normal D/Right and pickup replay'
}

function Read-Property([string]$Name) {
    $query=$db.OpenView("SELECT Value FROM Property WHERE Property = '$Name'")
    try { [void]$query.Execute(); $query.Fetch().StringData(1) } finally { [void]$query.Close() }
}
function Invoke-Msi([string]$Action,[string]$Package,[string]$Log) {
    $arguments=$Action,('"'+$Package+'"'),'/qn','/norestart','/L*v',('"'+$dir+'\'+$Log+'"')
    $code=(Start-Process "$env:SystemRoot/System32/msiexec.exe" -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru).ExitCode
    if ($code) { throw "Windows Installer returned ${code}: $dir/$Log" }
}
# A key transition updates the private HWND only. Time advances exclusively
# on T packets; compare every redraw against the last simulated image.
$keys=@{S=83;D=68;Cast=32;Reset=82}
$buttons=@{Idle=0;S=8;D=2;Cast=64;Reset=128}
$hashes=@{}
$hops=[ordered]@{}
function Send-Key([string]$Tag,[byte]$Key,[switch]$Down) {
    $previous=$metrics[-1].sha256
    if ((Read-Frame $Tag -VirtualKey $Key -Press:$Down) -cne $previous) { throw "Redraw changed pose: $Tag" }
}

function Advance([string]$Tag,[int]$Ticks,[string]$Action='Idle',[switch]$Png) {
    if (!$buttons.ContainsKey($Action) -or $Ticks -lt 1) { throw "Invalid test action at $Tag" }
    if ($keys[$Action]) { Send-Key "$Tag-down" $keys[$Action] -Down }
    # The host caps catch-up at 8 ticks. Carry from rounding up nanoseconds
    # stays below one tick across this entire replay.
    while ($Ticks) {
        $batch=[Math]::Min(8,$Ticks)
        $Ticks-=$batch
        $label=if ($Ticks) { "$Tag-remaining-$Ticks" } else { $Tag }
        $hashes[$label]=Read-Frame $label -ElapsedNs ([Math]::Ceiling($batch*1e9/60)) -Png:(!$Ticks -and $Png)
        $metrics[-1].expectedTicks=$batch
        $metrics[-1].expectedButtons=$buttons[$Action]
    }
    if ($keys[$Action]) { Send-Key "$Tag-up" $keys[$Action] }
    if ($Action -eq 'Reset' -and $hashes[$Tag] -cne $spawn) { throw "R failed: $Tag" }
}

# Project 3D snapshots expose X/Z, not Y. Measure the actual GPU silhouette:
# D for 16 ticks clears the central strip, giving a matched-phase background.
# Readback is bottom-up. Larger row indices mean the avatar moved UP.
function Get-ActorRow([int[]]$Pixels,[int[]]$Background) {
    $sum=$count=0
    for ($y=0;$y -lt $frameHeight;++$y) {
        $i=$y*$frameWidth+455
        for ($end=$i+50;$i -lt $end;++$i) {
            if ($Pixels[$i] -ne $Background[$i]) { $sum+=$y; ++$count }
        }
    }
    if ($count -lt 500) { throw "Not enough avatar pixels: $count" }
    return $sum/$count
}

function Test-Skills {
    $spawn=Read-Frame initial 0
    if ((Read-Frame focus 65) -cne $spawn) { throw 'Focus advanced game' }
    Advance idle16 16 -Png
    $idle=Frame-Words
    Advance idle24 8
    Advance idle25 1
    Advance idle32 7
    Advance resetWalk 1 Reset
    Advance walk16 16 D
    $background=Frame-Words
    $ground=Get-ActorRow $idle $background
    Advance walk24 8 D
    Advance walk25 1 -Png
    Advance walkPickup 1 Cast -Png
    foreach ($held in 1,8,9) {
        Advance "resetHop$held" 1 Reset
        Advance "held$held" $held Cast
        Advance "hop$held" (16-$held) -Png
        $rise=(Get-ActorRow (Frame-Words) $background)-$ground
        $hops["tick$held"]=[math]::Round($rise,2)
        Advance "land$held" 16
        if ($rise -lt 2 -or $hashes["land$held"] -cne $hashes.idle32) {
            throw "Space for $held ticks: rise=$rise pixels or landing failed"
        }
    }
    if ($hops.tick9 -le $hops.tick8) { throw 'Nine-tick release should hop higher than a tap' }
    Advance resetShort 1 Reset
    Advance held23 23 Cast
    Advance short 2
    Advance resetDash 1 Reset
    Advance held24 24 Cast -Png
    Advance dash 1 -Png
    Advance pickup 1 Cast -Png
    if ($hashes.held24 -ceq $hashes.idle24 -or $hashes.dash -cne $hashes.walk25 -or
        $hashes.pickup -cne $hashes.walkPickup -or $hashes.pickup -ceq $hashes.dash) {
        throw 'Dash or pickup differed from same-phase walk control'
    }

    Advance resetLong 1 Reset
    Advance held32 32 Cast
    Advance longDash 1
    Advance settled 8

    # Same final tick (32), one S and one D. Only the order and time between
    # the first and last rising edges differ: exactly 30, 31 and reversed.
    foreach ($path in 'combo','late','reverse') {
        Advance "$path-reset" 1 Reset
        if ($path -ne 'late') { Advance "$path-pause" 1 }
        Advance "$path-first" 1 ($path -eq 'reverse' ? 'D' : 'S')
        Advance "$path-gap" ($path -eq 'late' ? 29 : 28)
        Advance "$path-second" 1 ($path -eq 'reverse' ? 'S' : 'D')
        Advance $path 1 Cast -Png
    }
    if ($hashes.combo -ceq $hashes.late -or $hashes.late -cne $hashes.reverse) {
        throw 'GPU command order/window mismatch'
    }
    # Hold the last command button past recovery and the charge threshold:
    # a spent press may not pick up at the destination or dash again.
    Advance resetSpent 1 Reset
    Advance spentS 1 S
    Advance spentD 1 D
    Advance spentHold 32 Cast
    Advance spentRelease 1
    # R in the middle of a valid command must discard the S prefix.
    Advance resetPrefix 1 Reset
    Advance prefix 1 S
    Advance interrupt 1 Reset
    Advance suffix 1 D
    Advance interrupted 1 Cast
    Advance finalReset 1 Reset
}

$frameWidth,$frameHeight=960,540
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$metrics=[Collections.Generic.List[object]]::new()
$states=@{}
$game=$true
$bin=$out
$installed=$false
$product=$null
try {
    if ($VerifyInstall) {
        # Never upgrade or repair an existing MSI, even from an earlier test run.
        $bin=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) $layout.Install
        $reg='HKCU:\'+$layout.Registry
        $link=Join-Path ([Environment]::GetFolderPath('Programs')) $layout.Link
        if ($layout.Id -cnotmatch '^com\.neko233\.games\.g[0-9a-f]{24}$' -or (Test-Path -LiteralPath $bin) -or
            (Test-Path -LiteralPath $reg) -or (Test-Path -LiteralPath $link)) { throw 'Test product identity not fresh' }
        foreach ($parent in (Split-Path $bin),(Split-Path (Split-Path $bin))) {
            if ((Test-Path -LiteralPath $parent) -and ((Get-Item -LiteralPath $parent -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Refusing linked install folder'
            }
        }
        $installer=New-Object -ComObject WindowsInstaller.Installer
        $db=$installer.OpenDatabase($msi.FullName,0)
        $product=Read-Property 'ProductCode'
        $upgrade=Read-Property 'UpgradeCode'
        if ($product -cnotmatch '^\{[0-9A-Fa-f-]{36}\}$' -or [guid]$product -eq [guid]::Empty -or
            [guid]$upgrade -ne [guid]$layout.Upgrade -or (Read-Property 'ProductName') -cne $layout.Display -or
            (Read-Property 'ProductVersion') -cne $layout.Version -or $installer.ProductState($product) -ne -1 -or
            @($installer.RelatedProducts($upgrade)).Length -ne 0) { throw 'Not an isolated MSI' }
        Invoke-Msi /i $msi.FullName install.log
        $installed=$true
        if ($installer.ProductState($product) -ne 5 -or (Get-ItemProperty -LiteralPath $reg).Id -cne $layout.Id -or
            !(Test-Path -LiteralPath $link -PathType Leaf) -or
            (New-Object -ComObject WScript.Shell).CreateShortcut($link).TargetPath -ne (Join-Path $bin $exe.Name)) {
            throw 'Installed player or shortcut mismatch'
        }
        foreach ($name in $exe.Name,'update-bundle.ps1','update-player.ps1') {
            if ((Get-FileHash -LiteralPath "$bin/$name").Hash -cne (Get-FileHash -LiteralPath "$out/$name").Hash) {
                throw "Installed $name differs"
            }
        }
    }
    $start=[Diagnostics.ProcessStartInfo]::new((Join-Path $bin $exe.Name),'--verify')
    $start.UseShellExecute=$false
    $start.WorkingDirectory=$dir
    $start.CreateNoWindow=$true
    $start.WindowStyle='Hidden'
    $start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
    $start.Environment['LOCALAPPDATA']=[IO.Directory]::CreateDirectory("$dir/profile").FullName
    $proc=[Diagnostics.Process]::Start($start)
    try {
        $trace=$proc.StandardError.ReadToEndAsync()
        Test-Skills
        $proc.StandardInput.Close()
        if (!$proc.WaitForExit(8000) -or $proc.ExitCode) { throw 'Native probe failed' }
    } finally {
        try {
            if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
            $playerLog=$trace.GetAwaiter().GetResult()
            $playerLog | Set-Content -LiteralPath "$dir/renderer.txt"
        } finally { $proc.Dispose() }
    }
} finally {
    if ($installed) {
        Invoke-Msi /x $product uninstall.log
        if ($installer.ProductState($product) -ne -1 -or (Test-Path -LiteralPath $link) -or
            (Test-Path -LiteralPath $reg) -or (Test-Path -LiteralPath $bin)) { throw "Check MSI cleanup: $dir" }
    }
}
$renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
Get-GameTrace 0
$metrics | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/frames.json"
$phase=0
foreach ($entry in $metrics) {
    $s=$entry.state
    $phase=if ($entry.expectedButtons -eq 128) { 0 } else { $phase+[int]$entry.expectedTicks }
    if ($s.ticks -ne [int]$entry.expectedTicks -or $s.buttons -ne [int]$entry.expectedButtons -or $s.phase -ne $phase) {
        throw "Tick, input or phase mismatch at $($entry.tag)"
    }
    if ($entry.expectedButtons -eq 128 -and ($s.x -ne 0 -or $s.z -ne 0 -or $s.score -ne 0)) {
        throw "Incomplete R reset at $($entry.tag)"
    }
}
function Assert-Pose([string]$Tag,[double]$X,[double]$Z=0,[int]$Score=0) {
    $pose=$states[$Tag]
    if (!$pose -or $pose.x -ne $X -or $pose.z -ne $Z -or $pose.score -ne $Score -or
        ($pose.targetYaw -eq 100) -ne ($Score -eq 1)) {
        throw "Unexpected pose at ${Tag}: $($pose | ConvertTo-Json -Compress)"
    }
}
foreach ($tag in 'hop1','hop8','hop9','held23','short','held24','held32') { Assert-Pose $tag 0 }
foreach ($tag in 'walk25','dash','longDash','settled') { Assert-Pose $tag 1.92 }
foreach ($tag in 'walkPickup','pickup') { Assert-Pose $tag 1.92 0 1 }
foreach ($tag in 'combo-second','reverse','late') { Assert-Pose $tag 0.08 0.08 }
foreach ($tag in 'combo','spentHold','spentRelease') { Assert-Pose $tag 2.48 0.08 }
Assert-Pose interrupted 0.08
$report=[ordered]@{
    format='be.skill-win/1';applicationId=$layout.Id;backend=$renderer.Backend;renderer=$renderer.Adapter
    verifiedInstallAndCleanup=$installed;productCode=$product;exeBytes=$exe.Length;msiBytes=$msi.Length
    exeSha256=(Get-FileHash -LiteralPath $exe.FullName).Hash;msiSha256=(Get-FileHash -LiteralPath $msi.FullName).Hash
    readbacks=$metrics.Count;hopPixels=$hops;dashX=$states.dash.x;comboX=$states.combo.x
    lateX=$states.late.x;reverseX=$states.reverse.x;scoreAfterDash=$states.pickup.score
}
$report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath "$dir/summary.json"
[pscustomobject]$report
