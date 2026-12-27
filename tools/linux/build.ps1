#requires -Version 7.7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$OutDir,[Parameter(Mandatory)][string]$BaseScene,
    [ValidateRange(240,8192)][int]$Width=1920,[ValidateRange(240,8192)][int]$Height=1080,
    [string]$BaseTexture,[string]$BaseAudio,[string]$MainScene,[string]$IconDir,
    [switch]$Game,[switch]$Sprites,[string]$Project,[string]$ModuleDirectory,
    [System.Collections.IDictionary]$Identity,[int[]]$KeyboardMap,[int[]]$GamepadMap
)
$ErrorActionPreference='Stop'
if (!$IsLinux -or [Runtime.InteropServices.RuntimeInformation]::OSArchitecture -ne 'X64' -or
    [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') { throw 'Linux Vulkan Player builds require a native x64 Linux host' }
if ($Sprites) { throw 'Linux Vulkan Player requires a 3D project' }
if ($GamepadMap -and (($GamepadMap -join ',') -cne ((& "$PSScriptRoot/../gamepad-map.ps1") -join ','))) {
    throw 'Linux Vulkan Player currently supports keyboard input only'
}
if ($Game -and (!$ModuleDirectory -or !$Identity -or !$Project)) { throw 'Linux project Player requires the verified project and WBC inventory' }
$root=(Get-Item "$PSScriptRoot/../..").FullName
. "$root/tools/player-boundary.ps1"
. "$root/tools/wang.ps1"
$wang=Get-Wang
$compiler=Get-BeSha256File $wang
$dest=[IO.Path]::GetFullPath($OutDir,(Get-Location).Path)
$parent=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest)).FullName
$existing=Get-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
if ($existing -and (!$existing.PSIsContainer -or $existing.LinkType -or [IO.Directory]::EnumerateFileSystemEntries($dest).GetEnumerator().MoveNext())) {
    throw 'Linux Player requires an empty and unlinked output directory'
}
if ($Game) {
    if ([IO.File]::Exists("$Project/src/Duo.wang")) { throw 'Linux Vulkan Player does not support the Duo entry' }
    $particles=& "$root/tools/read-particle-settings.ps1" -Project $Project
    $post=& "$root/tools/read-post-settings.ps1" -Project $Project
    if (($particles -and $particles.enabled) -or ($post -and $post.enabled)) {
        throw 'Linux Vulkan Player does not support particles or post processing in this profile'
    }
}
$temp=[IO.Directory]::CreateDirectory((Join-Path $parent ('.be-linux-player-'+[guid]::NewGuid().ToString('N')))).FullName
try {
    Assert-BePlayerInput $BaseScene
    [IO.File]::Copy((Get-Item -LiteralPath $BaseScene).FullName,"$temp/scene.bemesh")
    Copy-BeDesktopMedia $temp $BaseTexture $BaseAudio
    $title='BlackEngine Player'
    if ($Game) {
        $snapshot=& "$root/tools/player-identity.ps1" -Project $Project
        if ($snapshot.applicationId -cne $Identity.applicationId -or $snapshot.version -cne $Identity.version -or
            $snapshot.build -ne $Identity.build -or $snapshot.title -cne $Identity.title) {
            throw 'Linux Player identity changed during staging'
        }
        $set=Read-BePlayerModules $ModuleDirectory 'linux' $Identity.applicationId $Identity.version $Identity.build
        if (!$set.Manifest.wbcComplete) { throw 'Linux Vulkan Player requires complete gameplay WBC' }
        foreach ($file in $set.Files.Keys) { [IO.File]::WriteAllBytes("$temp/$file",$set.Files[$file]) }
        $embed=& "$PSScriptRoot/build-embed.ps1"
        if ($embed.compiler -cne $compiler) { throw 'Wang Release compiler changed during Linux Player staging' }
        [IO.File]::Copy($embed.library,"$temp/libwang_embed.so")
        $title=$Identity.title
    }
    $keys=& "$root/tools/keyboard-map.ps1" -Map $KeyboardMap
    $config=[ordered]@{format='be.linux-player/1';title=$title;width=$Width;height=$Height;game=$Game.IsPresent;keyboard=$keys}
    [IO.File]::WriteAllText("$temp/player.json",($config | ConvertTo-Json -Compress))
    & "$PSScriptRoot/compile-shaders.ps1" -OutDir $temp | ForEach-Object { Write-Verbose $_ }
    $result=Invoke-BeBuildBin -Wang $wang -Entry "$PSScriptRoot/Player.wang" -OutDir $temp -ExtraArgs @(
        '--backend','native','--no-plugins','--target','x86_64-unknown-linux-gnu','--strip-editor') -TimeoutSeconds 600
    [IO.File]::Move($result.Exe,"$temp/BlackEnginePlayer")
    if ((Get-BeSha256File $wang) -cne $compiler) { throw 'Wang Release compiler changed during Linux Player compilation' }
    Push-Location -LiteralPath $temp
    try { Invoke-BeProcess "$temp/BlackEnginePlayer" @('--headless') 60 -SlotWaitSeconds 20 }
    finally { Pop-Location }
    $sums=foreach ($file in Get-ChildItem -LiteralPath $temp -File | Sort-Object Name) {
        (Get-BeSha256File $file.FullName)+'  '+$file.Name
    }
    [IO.File]::WriteAllLines("$temp/SHA256SUMS.txt",[string[]]$sums)
    if ([IO.Directory]::Exists($dest)) { [IO.Directory]::Delete($dest,$false) }
    [IO.Directory]::Move($temp,$dest)
    "Player=$dest/BlackEnginePlayer"
} finally {
    if ([IO.Directory]::Exists($temp)) { Remove-Item -LiteralPath $temp -Force -Recurse }
}
