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
$dir=[IO.Directory]::CreateDirectory("$root/build/framework-win/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Evidence: $dir"
$project="$dir/game"
$out="$dir/windows"
& "$root/tools/new-framework-game.ps1" -Project $project -Template demo3d *> "$dir/create.log"
$layout=Get-PlayerLayout (& "$root/tools/player-identity.ps1" -Project $project -RequireGraph)
& "$root/tools/player.ps1" windows -Project $project -GraphicsBackend $GraphicsBackend -OutDir $out *> "$dir/build.log"
$msi=Get-Item -LiteralPath "$out/blackengine-player-$($layout.Version)-windows-x64.msi"
$exe=Get-Item -LiteralPath "$out/BlackEnginePlayer.exe"
$probe=Get-Content -LiteralPath "$out/evidence/game.json" -Raw | ConvertFrom-Json
if ($probe.reference -ne $false -or $probe.moved.x -ne -1.92 -or $probe.pickup.score -ne 1) {
    throw 'Expected the packaged custom project to reverse the D/Right keyboard replay'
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
function Tap-Key([string]$Tag,[int]$Key) {
    $null=Read-Frame "$Tag-down" -VirtualKey $Key -Press
    $null=Read-Frame "$Tag-up" -VirtualKey $Key
}
function Test-Movement {
    $spawn=Read-Frame initial 0
    $null=Read-Frame focus 65
    # Compare controls at the SAME animation phase; idle and opposed must
    # match exactly, and motion must change the actual GPU image either way.
    $hashes=@{}
    foreach ($path in 'idle','opposed','D','A') {
        $keys=switch ($path) { opposed {65;68} D {68} A {65} }
        foreach ($key in $keys) { $null=Read-Frame "$path-down-$key" -VirtualKey $key -Press }
        $null=Read-Frame "$path-8" -ElapsedNs 133333334
        $null=Read-Frame "$path-16" -ElapsedNs 133333334
        $hashes[$path]=Read-Frame $path -ElapsedNs 133333334 -Png
        if ($path -eq 'idle') { $idle=Frame-Words }
        if ($path -in 'D','A') {
            # Ignore the center (where the idle actor disappears). In this
            # pinned 960x540 view only the destination side may gain pixels.
            $moved=Frame-Words
            $left=$right=0
            for ($i=0;$i -lt $moved.Length;++$i) {
                if ($idle[$i] -eq $moved[$i]) { continue }
                $x=$i % $frameWidth
                if ($x -lt 420) { ++$left }
                if ($x -ge 540) { ++$right }
            }
            $metrics[-1].changedLeft=$left
            $metrics[-1].changedRight=$right
            if (($path -eq 'D' -and ($left -lt 500 -or $right)) -or
                ($path -eq 'A' -and ($right -lt 500 -or $left))) {
                throw "Incorrect GPU movement for ${path}: changed left=$left right=$right"
            }
        }
        foreach ($key in $keys) { $null=Read-Frame "$path-up-$key" -VirtualKey $key }
        Tap-Key "$path-space" 32
        $null=Read-Frame "$path-pickup" -ElapsedNs 16666667
        Tap-Key "$path-reset" 82
        if ((Read-Frame "$path-spawn" -ElapsedNs 16666667) -cne $spawn) { throw "R failed after $path" }
    }
    if ($hashes.idle -cne $hashes.opposed -or $hashes.D -ceq $hashes.A -or $hashes.idle -cin $hashes.D,$hashes.A) {
        throw 'Unexpected GPU results for idle, opposed, D and A at tick 24'
    }
    Tap-Key forward 87
    $null=Read-Frame vertical -ElapsedNs 16666667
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
        if ([guid]$upgrade -ne [guid]$layout.Upgrade -or (Read-Property 'ProductName') -cne $layout.Display -or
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
        Test-Movement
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
            (Test-Path -LiteralPath $reg) -or (Test-Path -LiteralPath "$bin/$($exe.Name)")) { throw "Check MSI cleanup: $dir" }
    }
}
$renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
Get-GameTrace 0
$metrics | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$dir/frames.json"
$directions=@{idle=0;opposed=0;D=-1;A=1}
$buttons=@{idle=0;opposed=3;D=2;A=1}
foreach ($path in $directions.Keys) {
    foreach ($tick in 8,16,24) {
        $tag=$tick -eq 24 ? $path : "$path-$tick"
        $pose=$states[$tag]
        if ($pose.buttons -ne $buttons[$path] -or $pose.phase -ne $tick -or
            $pose.x -ne ($directions[$path]*$tick*0.08) -or $pose.z -ne 0 -or $pose.score -ne 0) {
            throw "Unexpected movement at $tag"
        }
    }
    $pickup=$states["$path-pickup"]
    if ($pickup.phase -ne 25 -or $pickup.x -ne $pose.x -or $pickup.score -ne [Math]::Abs($directions[$path]) -or
        ($pickup.targetYaw -eq 100) -ne ($path -eq 'A') -or $states["$path-spawn"].score -ne 0) {
        throw "Unexpected pickup/reset at $path"
    }
}
if ($states.vertical.z -ne -0.08 -or $states.vertical.x -ne 0) { throw 'Vertical input changed' }
$report=[ordered]@{
    format='be.framework-win/1';applicationId=$layout.Id;backend=$renderer.Backend;renderer=$renderer.Adapter
    verifiedInstallAndCleanup=$installed;productCode=$product;exeBytes=$exe.Length;msiBytes=$msi.Length
    exeSha256=(Get-FileHash -LiteralPath $exe.FullName).Hash;msiSha256=(Get-FileHash -LiteralPath $msi.FullName).Hash
    readbacks=$metrics.Count;idle=$states.idle.x;opposed=$states.opposed.x;D=$states.D.x;A=$states.A.x;W=$states.vertical.z
}
$report | ConvertTo-Json | Set-Content -LiteralPath "$dir/summary.json"
[pscustomobject]$report
