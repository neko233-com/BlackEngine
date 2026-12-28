#requires -Version 7.7
# The optional evaluator is MIT-licensed Purism Core. Never execute an
# installer or trust a library name, URL or digest supplied by a project.
[CmdletBinding()]
param([ValidateSet('native','web','mobile','both')][string]$Target='both',[switch]$Offline)
$ErrorActionPreference='Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/wang.ps1"
$version='1.1.0'
$base='https://github.com/SakuraMotion/PurismCore/releases/download/v1.1.0/'
$licenseHash='0c420f717a04a7bbc4cd3c652c83e77d0d7883a14b363d60af94ff6cdf3b7768'
$webHash='48ce3fcad8e420c4870d4c7895bafa490527dec21901f965b3ac158554f5de79'
$mobileHash='56387c85c5978da63e364492bb50ecd4220f9998e27a376691d15c1de51c3913'
$native=@{
    'macos-arm64'=@('dll/macos/arm64/libPurismCore.1.1.0.dylib','bd122384f172118d458c119cc2c8a7a48beef4a3b1e06f2d9bf51542a297dcd5')
    'macos-x64'=@('dll/macos/x86_64/libPurismCore.1.1.0.dylib','b7963db610cebe8f458b2356061e56aca32f2a4e812fc0cc79576c1626d49f95')
    'windows-x64'=@('dll/windows/x86_64/PurismCore.dll','261c484adfea81cf59eb2aaa051b55be3a8576567b7285c770c194a79df4f6af')
    'windows-arm64'=@('dll/windows/arm64/PurismCore.dll','e412639f6b2f2f97dc14d95ad9a06791f757e87b05e18f525d5113381d86d95f')
    'linux-x64'=@('dll/linux/x86_64/libPurismCore.so.1.1.0','237b36498e85d8e5fe0278418af93b794a063e2a96dc17409a3058eaf4ec90e4')
    'linux-arm64'=@('dll/linux/arm64/libPurismCore.so.1.1.0','d4cedff155f441cb1bb35d538b6d0db6c3472484d3c3282d9a5f963e87309497')
}
$os=if($IsWindows){'windows'}elseif($IsMacOS){'macos'}else{'linux'}
$platform="$os-$([Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString().ToLowerInvariant())"
if($Target -ne 'web' -and !$native.Contains($platform)){throw "No Live2D evaluator for $platform"}
$homeDir=if($env:BLACKENGINE_RUNTIME_ROOT){$env:BLACKENGINE_RUNTIME_ROOT}else{[Environment]::GetFolderPath('LocalApplicationData','DoNotVerify')}
if(![IO.Path]::IsPathFullyQualified($homeDir)){throw 'Expected absolute runtime storage'}
$cache=[IO.Path]::Combine($homeDir,'BlackEngine','live2d',"purism-$version")
function Ensure-PlainDirectory([string]$Path){
    for($p=$Path;$p;$p=[IO.Path]::GetDirectoryName($p)){
        if([IO.Path]::Exists($p) -and ([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint)){throw "Linked Live2D cache: $p"}
    }
    $null=[IO.Directory]::CreateDirectory($Path)
}
function Test-PinnedFile([string]$File,[string]$Hash){
    if(![IO.File]::Exists($File)){return $false}
    $f=Get-Item -LiteralPath $File -Force
    if($f.LinkType -or $f.PSIsContainer -or (!$IsWindows -and $f.UnixStat.ItemType -ne 'File')){throw "Unsafe Live2D cache file: $File"}
    return $f.Length -le 16MB -and (Get-BeSha256File $File) -ceq $Hash
}
function Install-PinnedAsset([string]$Key,[string]$Relative,[string]$Hash,[string]$ArchiveHash){
    $web=$Key -eq 'web'
    $targetDir=Join-Path $cache $Key
    Ensure-PlainDirectory $targetDir
    $dest=Join-Path $targetDir ([IO.Path]::GetFileName($Relative))
    if((Test-PinnedFile $dest $Hash) -and (Test-PinnedFile "$targetDir/LICENSE" $licenseHash) -and
       ($web -or $Target -eq 'native' -or (Test-PinnedFile "$targetDir/PurismCoreBundle.h" $mobileHash))){return $dest}
    if($Offline -or $env:BLACKENGINE_OFFLINE -ceq '1'){throw "Live2D runtime missing or corrupt in offline mode: $Key"}
    $scratch="$cache/.download-$([guid]::NewGuid().ToString('N'))"
    $stem="PurismCore-v$version"+($web ? '-Web' : '')
    Ensure-PlainDirectory $scratch
    try{
        $zipPath="$scratch/runtime.zip"
        $client=[Net.Http.HttpClient]::new()
        try{
            $client.Timeout=[TimeSpan]::FromMinutes(4)
            $client.MaxResponseContentBufferSize=32MB
            $client.DefaultRequestHeaders.UserAgent.ParseAdd('BlackEngine-Live2D/1')
            $bytes=$client.GetByteArrayAsync("$base$stem.zip").GetAwaiter().GetResult()
            if([Convert]::ToHexStringLower([Security.Cryptography.SHA256]::HashData($bytes)) -cne $ArchiveHash){throw 'Live2D archive digest mismatch'}
            [IO.File]::WriteAllBytes($zipPath,$bytes)
        }finally{$client.Dispose()}
        $zip=[IO.Compression.ZipFile]::OpenRead($zipPath)
        try{
            $entries=[ordered]@{'LICENSE'=$licenseHash}
            $entries[$Relative]=$Hash
            if(!$web){$entries['bundle/PurismCoreBundle.h']=$mobileHash}
            foreach($leaf in $entries.Keys){
                $e=$zip.GetEntry("$stem/$leaf")
                if(!$e -or $e.Length -le 0 -or $e.Length -gt 16MB){throw "Missing or invalid Live2D archive entry: $leaf"}
                $path=Join-Path $scratch $e.Name
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e,$path,$false)
                if(!(Test-PinnedFile $path $entries[$leaf])){throw "Invalid Live2D entry digest: $leaf"}
            }
        }finally{$zip.Dispose()}
        [IO.File]::Move("$scratch/LICENSE","$targetDir/LICENSE",$true)
        if(!$web){[IO.File]::Move("$scratch/PurismCoreBundle.h","$targetDir/PurismCoreBundle.h",$true)}
        [IO.File]::Move((Join-Path $scratch ([IO.Path]::GetFileName($Relative))),$dest,$true)
        return $dest
    }finally{
        foreach($leaf in 'runtime.zip','LICENSE','PurismCoreBundle.h',([IO.Path]::GetFileName($Relative))){[IO.File]::Delete((Join-Path $scratch $leaf))}
        [IO.Directory]::Delete($scratch)
    }
}
Ensure-PlainDirectory $cache
$gate=[Threading.Mutex]::new($false,'be-purism-'+(Get-BeSha256Text $cache))
$held=$false
try{
    try{$held=$gate.WaitOne([TimeSpan]::FromMinutes(8))}catch [Threading.AbandonedMutexException]{$held=$true}
    if(!$held){throw 'Live2D runtime preparation timed out'}
    $result=[ordered]@{name='PurismCore';version=$version;platform=$platform}
    if($Target -ne 'web'){
        $spec=$native[$platform]
        $result.library=Install-PinnedAsset $platform $spec[0] $spec[1] 'ae1b32af28a06b27f47cda61f8b5f5d4caa047dc856cdde1d6d839b850b6a70c'
        $result.librarySha256=$spec[1]
        if($Target -ne 'native'){
            $result.header=Join-Path (Split-Path $result.library) 'PurismCoreBundle.h'
            $result.headerSha256=$mobileHash
        }
    }
    if($Target -in 'web','both'){
        $result.web=Install-PinnedAsset 'web' 'Core/purismcore.js' $webHash 'ee229d1b28c33a9f57f02c777f8633141042cd771e5e47bf4795ba345b3a0b39'
        $result.webSha256=$webHash
    }
    $result.licenseSha256=$licenseHash
    return $result
}finally{if($held){$gate.ReleaseMutex()};$gate.Dispose()}
