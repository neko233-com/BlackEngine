#requires -Version 7.5
# All commands target the hidden player process. No desktop input or shared profile.
param([ValidateSet('d3d12','wgl')][string]$GraphicsBackend='d3d12',[switch]$Sprites,[switch]$VerifyInstall)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/identity.ps1"
. "$PSScriptRoot/read-frame.ps1"
. "$PSScriptRoot/renderer-probe.ps1"
$root=(Get-Item "$PSScriptRoot/../..").FullName
$dir=[IO.Directory]::CreateDirectory("$root/build/live-emitter/$([guid]::NewGuid().ToString('N'))").FullName
Write-Host "Evidence: $dir"
$template=$Sprites ? 'demo2d' : 'demo3d'
$clock=$Sprites ? 'tick' : 'phase'
$project="$dir/game"
$null=& "$root/tools/templates.ps1" -Action Create -Id $template -ScenePreset gameplay -Project $project
$layout=Get-PlayerLayout (& "$root/tools/player-identity.ps1" -Project $project)
$file="$project/assets/particles.json"
$fx=[ordered]@{format='blackengine.particles/1';enabled=$true;canvas=$Sprites.IsPresent
    seed=233;count=48;life=48;interval=24;x=0;y=1000;z=0;rgb='FFB84D'}
$fx | ConvertTo-Json | Set-Content -LiteralPath $file
& "$root/tools/player.ps1" windows -Project $project -GraphicsBackend $GraphicsBackend -OutDir "$dir/windows" *> "$dir/build.log"
$profile=[IO.Directory]::CreateDirectory("$dir/profile").FullName
$cache=Join-Path $profile $layout.Cache
$active="$cache/active.bepack"
$feed="$dir/feed"
$bin="$dir/windows"
$key=[Security.Cryptography.ECDsa]::Create([Security.Cryptography.ECCurve+NamedCurves]::nistP256)
function Publish([int]$version) {
    & "$root/tools/publish-bundle.ps1" -Project $project -OutDir $feed -Signer $key -Version $version -CookCache "$dir/cook" >> "$dir/updates.log"
    $log=@(& $update -PublicKey "$dir/key.der" -Cache $cache -SourceDir $feed -Bucket 0)
    $log >> "$dir/updates.log"
    if ($version -gt 1 -and !($log -match "active version=$version fetched=0 reused=[1-9]\d* bytes=0")) {
        throw "Unexpected asset downloads at version $version"
    }
}
$start=[Diagnostics.ProcessStartInfo]::new()
$start.ArgumentList.Add('--verify')
$start.UseShellExecute=$false
$start.WorkingDirectory=$dir
$start.CreateNoWindow=$true
$start.WindowStyle='Hidden'
$start.RedirectStandardInput=$start.RedirectStandardOutput=$start.RedirectStandardError=$true
$start.Environment['LOCALAPPDATA']=$profile
$game=$true
$frameWidth,$frameHeight=960,540
$frame=[byte[]]::new($frameWidth*$frameHeight*4)
$metrics=[Collections.Generic.List[object]]::new()
$states=@{}
$proc=$null
$installed=$false
try {
    if ($VerifyInstall) {
        # Only the random identity created above. Never repair, upgrade or
        # uninstall an existing product, including another test run's.
        $bin=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) $layout.Install
        $reg='HKCU:\'+$layout.Registry
        $link=Join-Path ([Environment]::GetFolderPath('Programs')) $layout.Link
        if ($layout.Id -cnotmatch '^com\.neko233\.games\.g[0-9a-f]{24}$' -or
            (Test-Path -LiteralPath $bin) -or (Test-Path -LiteralPath $reg) -or (Test-Path -LiteralPath $link)) {
            throw 'Test product identity not fresh'
        }
        foreach ($parent in (Split-Path $bin),(Split-Path (Split-Path $bin))) {
            if ((Test-Path -LiteralPath $parent) -and ((Get-Item -LiteralPath $parent -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
                throw 'Refusing linked install folder'
            }
        }
        $msi=(Get-Item -LiteralPath "$dir/windows/blackengine-player-1.0.0-windows-x64.msi").FullName
        $installer=New-Object -ComObject WindowsInstaller.Installer
        $db=$installer.OpenDatabase($msi,0)
        function Property([string]$Name) {
            $query=$db.OpenView("SELECT Value FROM Property WHERE Property = '$Name'")
            try { [void]$query.Execute(); $query.Fetch().StringData(1) } finally { [void]$query.Close() }
        }
        $product=Property 'ProductCode'
        if ([guid](Property 'UpgradeCode') -ne [guid]$layout.Upgrade -or
            (Property 'ProductName') -cne $layout.Display -or $installer.ProductState($product) -ne -1 -or
            @($installer.RelatedProducts((Property 'UpgradeCode'))).Length -ne 0) { throw 'Not an isolated MSI' }
        $msiexec="$env:SystemRoot/System32/msiexec.exe"
        $argsMsi='/i',('"'+$msi+'"'),'/qn','/norestart','/L*v',('"'+$dir+'\install.log"')
        if ((Start-Process $msiexec -ArgumentList $argsMsi -Wait -WindowStyle Hidden -PassThru).ExitCode) { throw 'MSI install failed' }
        $installed=$true
        if ($installer.ProductState($product) -ne 5 -or (Get-ItemProperty -LiteralPath $reg).Id -cne $layout.Id -or
            (New-Object -ComObject WScript.Shell).CreateShortcut($link).TargetPath -ne (Join-Path $bin 'BlackEnginePlayer.exe')) {
            throw 'Installed player or shortcut mismatch'
        }
        foreach ($name in 'BlackEnginePlayer.exe','update-bundle.ps1','update-player.ps1') {
            if ((Get-FileHash "$bin/$name").Hash -cne (Get-FileHash "$dir/windows/$name").Hash) { throw "Installed $name differs" }
        }
    }
    $start.FileName="$bin/BlackEnginePlayer.exe"
    $update="$bin/update-bundle.ps1"
    [IO.File]::WriteAllBytes("$dir/key.der",$key.ExportSubjectPublicKeyInfo())
    Publish 1
    $proc=[Diagnostics.Process]::Start($start)
    $trace=$proc.StandardError.ReadToEndAsync()
    $null=Read-Frame initial 0
    $null=Read-Frame focus 65
    $original=Read-Frame baked -ElapsedNs 133333334 -Png
    $settings=Get-Content "$project/game.settings.json" -Raw | ConvertFrom-Json
    $settings.speed=2
    $settings | ConvertTo-Json | Set-Content "$project/game.settings.json"
    Publish 2
    if ((Read-Frame speed) -cne $original) { throw 'Speed edit reset emitter' }
    $null=Read-Frame move -VirtualKey 68 -Press
    $null=Read-Frame advance -ElapsedNs 16666667
    $fx.canvas=$true
    $fx.rgb='21FF61'
    $fx.seed=987
    $fx['count']=73
    $fx.interval=16
    $fx.life=36
    $fx.x=-1100
    $fx.y=-700
    $fx | ConvertTo-Json | Set-Content $file
    Publish 3
    $null=Read-Frame changed
    $green=Read-Frame canvas -ElapsedNs 66666667 -Png
    # Supply a correctly checksummed, higher local generation with an invalid count.
    $bad=[IO.File]::ReadAllBytes($active)
    [BitConverter]::GetBytes([int]4).CopyTo($bad,4)
    [BitConverter]::GetBytes([int]4097).CopyTo($bad,36)
    [Security.Cryptography.SHA256]::HashData([IO.MemoryStream]::new($bad,0,$bad.Length-32)).CopyTo($bad,$bad.Length-32)
    [IO.File]::WriteAllBytes("$active.tmp",$bad)
    [IO.File]::Move("$active.tmp",$active,$true)
    if ((Read-Frame corrupt) -cne $green) { throw 'Bad candidate replaced live effect' }
    $fx.enabled=$false
    $fx | ConvertTo-Json | Set-Content $file
    Publish 4
    $off=Read-Frame disabled -Png
    if ($off -ceq $green) { throw 'Canvas draw did not change the framebuffer' }
    $null=Read-Frame muted -ElapsedNs 16666667
    # BPK3 restores the baked mode without touching gameplay time.
    Remove-Item -LiteralPath $file
    Publish 5
    $null=Read-Frame restored
    $null=Read-Frame restarted -ElapsedNs 66666667 -Png
    $proc.StandardInput.Close()
    if (!$proc.WaitForExit(8000) -or $proc.ExitCode) { throw 'Native probe failed' }
    $playerLog=$trace.GetAwaiter().GetResult()
} finally {
    $key.Dispose()
    if ($proc) {
        if (!$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
        $trace.GetAwaiter().GetResult() | Set-Content "$dir/renderer.txt"
        $proc.Dispose()
    }
    if ($installed) {
        $argsMsi='/x',$product,'/qn','/norestart','/L*v',('"'+$dir+'\uninstall.log"')
        if ((Start-Process $msiexec -ArgumentList $argsMsi -Wait -WindowStyle Hidden -PassThru).ExitCode -or
            $installer.ProductState($product) -ne -1 -or (Test-Path -LiteralPath $link) -or
            (Test-Path -LiteralPath $reg) -or (Test-Path -LiteralPath "$bin/BlackEnginePlayer.exe")) {
            throw "Check isolated MSI cleanup: $dir"
        }
    }
}
$renderer=Get-PlayerRenderer $playerLog $GraphicsBackend
Get-GameTrace 0
# 3D phase is the host animation clock, not the number of gameplay steps.
# Check actual displacement as well, including while the emitter is muted.
$expected=0,0,8,8,8,10,10,18,18,18,20,20,28
for ($i=0;$i -lt $expected.Length;$i++) {
    $steps=[Math]::Max(0,$expected[$i]-8)
    $position=$Sprites ? (64+$steps*46/60.0) : ($steps*0.08)
    $time=$Sprites ? $expected[$i] : ($expected[$i]-$steps/2)
    if ($metrics[$i].state[$clock] -ne $time -or [Math]::Abs($metrics[$i].state.x-$position) -gt 0.001) {
        throw "Gameplay discontinuity at frame $i"
    }
}
$vfx=@(($playerLog -split '\r?\n') -cmatch '^VFX ')
$commits=@(($playerLog -split '\r?\n') -cmatch '^BE4 active=')
if (($commits -join ' ') -cne 'BE4 active=1 BE4 active=2 BE4 active=3 BE4 active=4 BE4 active=5' -or
    [regex]::Matches($playerLog,'BE4 reused speed=2').Count -ne 4 -or
    $vfx.Count -ne 11 -or $vfx[2] -cne $vfx[3] -or $vfx[2] -cne $vfx[-1] -or
    $vfx[2] -cnotmatch '^VFX tick=8 active=48 canvas=[01] hash=2065112692$' -or
    $vfx[6] -cnotmatch '^VFX tick=0 active=0 canvas=1 ' -or
    $vfx[7] -cnotmatch '^VFX tick=8 active=73 canvas=1 ' -or $vfx[7] -cne $vfx[8]) {
    throw 'Unexpected emitter clock, rollback or asset reuse; inspect renderer.txt'
}
[ordered]@{template=$template;renderer=$renderer;commits=$commits;frames=$metrics;emitter=$vfx
    applicationId=$layout.Id;installedAndRemoved=$installed;binary=$start.FileName} |
    ConvertTo-Json -Depth 6 | Set-Content "$dir/report.json"
Write-Host "PASS $template $GraphicsBackend live particle updates"
